"""Prototype narrator: turn one resident's structured context into short English prose.

The prose carries the situation (who, where, needs, neighbours, memories). The choices stay exact
and structured at the end so the world can still validate the reply. Ported to GDScript once the
variant is chosen (see TODO.md, "Compact thought prompts").

usage: python narrator.py <user_prompt.json> [out.json]
"""
import json
import sys

QUIET_NEEDS = ("comfortable", "")


def _list(items):
    items = [str(item) for item in items if str(item)]
    if not items:
        return ""
    if len(items) == 1:
        return items[0]
    return ", ".join(items[:-1]) + " and " + items[-1]


def narrate(entry: dict) -> dict:
    name = entry["name"]
    character = entry.get("character", {})
    needs = entry.get("needs", {})
    lines = []
    who = f"{name} is a {entry.get('species', 'resident')}"
    if character.get("usual_activities"):
        who += f" ({character['usual_activities'].rstrip('.')})"
    lines.append(who + ".")
    if character.get("voice"):
        lines.append(f"Voice: {character['voice'].rstrip('.')}.")
    if character.get("traits"):
        lines.append(f"Temperament: {character['traits']}.")
    if character.get("wolfy"):
        lines.append(character["wolfy"])
    place = entry.get("location", {}).get("place") or entry.get("region", "")
    lines.append(f"It is day {entry.get('day', 1)}, {entry.get('time', '')} ({entry.get('time_period', '')}), "
                 f"{entry.get('weather', 'calm')}. {name} is at {place} and is feeling {needs.get('feeling', 'fine')}.")
    pressing = []
    for key in ("hunger", "thirst", "fatigue", "social", "boredom", "damp", "warmth", "unease", "homesickness"):
        value = needs.get(key)
        if isinstance(value, (int, float)) and value >= 60:
            pressing.append(f"{key} is high ({value})")
    if needs.get("summary") not in QUIET_NEEDS:
        pressing.insert(0, str(needs.get("summary")))
    if pressing:
        lines.append("Needs: " + _list(pressing) + ".")
    nearby = entry.get("nearby", {})
    near = _list(nearby.get("places", []))
    if near:
        lines.append(f"Close by: {near}.")
    for neighbour in entry.get("surroundings", {}).get("neighbours", []):
        lines.append(f"{neighbour['what']}, {neighbour['where']}.")
    density = entry.get("surroundings", {}).get("density", {})
    notable = [f"{word} {thing}" for thing, word in density.items() if word in ("dense", "many", "some")]
    if notable:
        lines.append("Around: " + _list(notable) + ".")
    for relation in entry.get("relationships", []):
        lines.append(f"Knows {relation.get('resident')} (familiarity {relation.get('familiarity')}).")
    if entry.get("last_action_result"):
        lines.append(f"Last: {entry['last_action_result']}")
    for event in entry.get("recent_events", []):
        lines.append(f"Remembers: {event if isinstance(event, str) else json.dumps(event, ensure_ascii=False)}")
    thoughts = entry.get("recent_thoughts", [])
    if thoughts:
        lines.append("Recent thoughts (do not repeat): " + " | ".join(
            t if isinstance(t, str) else str(t.get("thought", t)) for t in thoughts))
    if entry.get("mailbox", {}).get("unread_count"):
        lines.append(f"There are {entry['mailbox']['unread_count']} unread letters.")
    goals = [f"{goal['id']} ({goal['label']}; start with {', '.join(goal['next_steps'])})"
             for goal in entry.get("goal_ledger", [])]
    return {
        "id": entry["id"],
        "situation": " ".join(lines),
        "offered_actions": entry.get("offered_actions", []),
        "goals": goals,
    }


def main(prompt_path: str, out_path: str = "") -> None:
    context = json.load(open(prompt_path, encoding="utf-8"))
    narrated = [narrate(entry) for entry in context]
    text = json.dumps(narrated, ensure_ascii=False)
    before = len(json.dumps(context, ensure_ascii=False))
    print(f"JSON {before} chars -> narrated {len(text)} chars ({100 * len(text) // before}%)")
    if out_path:
        open(out_path, "w", encoding="utf-8").write(text)


if __name__ == "__main__":
    main(*sys.argv[1:3])
