"""Remove residual background color from the edge of a keyed sprite."""

import numpy as np
from PIL import Image
from scipy import ndimage, sparse
from scipy.sparse.linalg import spsolve


NEIGHBORS = np.ones((3, 3), dtype=bool)


def solve_edge_opacity(rgb, opacity, unknown):
    """Solve Levin et al.'s matting Laplacian with fixed opacity outside the edge band."""
    indices = np.arange(opacity.size).reshape(opacity.shape)
    centers = ndimage.binary_dilation(unknown, structure=NEIGHBORS)
    centers[[0, -1], :] = False
    centers[:, [0, -1]] = False
    rows, columns, coefficients = [], [], []
    identity = np.eye(9)
    regularization = 1e-7 * np.eye(3)
    for y, x in np.argwhere(centers):
        window = (slice(y-1, y+2), slice(x-1, x+2))
        colors = rgb[window].reshape(9, 3)
        centered = colors - colors.mean(axis=0)
        covariance = (centered.T @ centered + regularization) / 9
        block = identity - (1 + centered @ np.linalg.solve(covariance, centered.T)) / 9
        ids = indices[window].ravel()
        rows.extend(np.repeat(ids, 9))
        columns.extend(np.tile(ids, 9))
        coefficients.extend(block.ravel())
    laplacian = sparse.coo_matrix((coefficients, (rows, columns)), shape=(opacity.size, opacity.size)).tocsr()
    uncertain = unknown.ravel()
    alpha = opacity.ravel().copy()
    system = laplacian[uncertain, :]
    alpha[uncertain] = spsolve(system[:, uncertain], -(system[:, ~uncertain] @ alpha[~uncertain]))
    return np.clip(alpha.reshape(opacity.shape), 0, 1)


def refine_edges(source, sprite, key):
    if min(sprite.size) < 3:
        return sprite  # The solver needs a complete 3 × 3 neighborhood.

    rgba = np.array(sprite)
    opacity = rgba[..., 3] / 255
    visible = opacity > 0
    interior = ndimage.binary_erosion(visible, structure=NEIGHBORS, iterations=2, border_value=1)
    raw = np.array(source.convert("RGB").resize(sprite.size, Image.Resampling.NEAREST))
    background_distance = np.abs(raw.astype(float) - key).max(axis=-1)
    unknown = visible & ~interior & (background_distance <= 100)
    if not unknown.any():
        return sprite

    alpha = solve_edge_opacity(raw / 255, opacity, unknown)
    alpha[unknown & (alpha <= .15)] = 0
    alpha[unknown & (alpha >= .97)] = 1
    alpha = np.minimum(alpha, opacity)
    rgba[..., 3] = np.rint(255 * alpha).astype(np.uint8)

    # Undo the cream (or other key color) mixed into pixels receiving a softer alpha.
    mixed = unknown & (rgba[..., 3] > 0) & (alpha < opacity)
    blend = alpha[mixed, None]
    foreground = (raw[mixed] - (1 - blend) * key) / blend
    rgba[mixed, :3] = np.rint(np.clip(foreground, 0, 255)).astype(np.uint8)
    return Image.fromarray(rgba).copy()
