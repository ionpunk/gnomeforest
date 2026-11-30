# GnomeForest

GnomeForest continues the retired GnomeWorld project, which it descends from.

A Windows desktop first playable set in the Wild Deep. Watch the ten Wild Deep villagers and the forest animals go about their day, select a resident to read their thoughts, or leave a letter for a villager at the letter post.

## Play

Run [start-local-qwen-game.cmd](start-local-qwen-game.cmd) to start the local Ollama model (Qwen3 4B from `F:\ollama\models`) and launch the game in one click, or [play.cmd](play.cmd) to launch the game alone. The launcher searches for the Godot executable on PATH, at `C:\Godot\godot.exe`, and in Kevin’s Godot download. Pass the executable path as its first argument to use another install. You can also open [project.godot](project.godot) in Godot 4.7.2 and press F6 from the glade scene or F5 from the project.

Drag the map to pan, scroll to zoom around the pointer, or use the arrow keys or WASD. Open **Glade** for the clock, visit count, food stores, and a button to recenter the view. Use **Pause** or press **P** to freeze the simulation and new model requests; choose **Resume** or press **P** again to continue. **Observe (O)** hides interactive UI for watching the grove. **Dev tools**, beside Observe, lets you set clear skies, soft mist, or gentle drizzle for the current visit; choose **Natural weather** to restore the clock-driven pattern. Press **F11** to toggle fullscreen. The small label in the bottom-left corner shows the running build's commit (`build 80a025e`), or `build unknown` for a copy without git metadata. Press **1**, **2**, or **3** to select and reveal the first three residents at the current zoom. Click a resident on the map or choose their portrait to open their details. **Stats** shows current activity, mood, and needs; **Attributes** holds species, abilities, movement speed, and personality. **Thoughts** shows the current thought, the resident’s **Journal** shows recent memories, and **Goals** shows the current goal as a checklist (done steps ticked, the current step marked) above earlier goals and plain actions, newest first, with how each ended; **Environment** lists in tiny text the values the thought writer and the chooser receive for that resident. A small lightning bolt beside **Dev tools** shows the portrait of the resident the chooser decides next (outlined while it is deciding); click it to open that resident. The five small squares beside the name show what the resident is carrying; hover one for its name, quantity and use. With the tabs focused, use Left and Right to switch pages. Choose **Close** or press Escape to return focus to the portrait. Select **Show on map** to find them at your current zoom. Open the top-right **Journal** for the glade-wide log and letter post. Choose **Note history** or click the letter post to read your saved notes. The history shows full notes, newest first, with the day you left them and which villager read them. Choose **Leave a note** in the journal or at the post to write, and pick who the letter is for. Its addressee can choose to walk to the post and read it. The game records activity, thought text, the clock, food, notes, and visits. On return, it simulates elapsed time up to one in-game day. The journal recaps meals, notes read, seed sorting, mine work, stump meetings, and Bramble’s western walk when they happen while you are away. Its entries are grouped by glade day. Tab to the journal scrollbar and use the arrow keys to read earlier entries. Enable **Brook ambience** in Settings for quiet running water. It starts off and the game remembers your choice. One glade minute takes 0.55 real seconds. Saves and settings use separate alternating JSON files in `%APPDATA%\GnomeForest`.

The navigable forest now spans 56 × 42 tiles. A minimap marks regions, trails, residents, landmarks, and the camera view; click it to move the camera. The east trail crosses the brook, passes the far-bank lookout, and reaches a small pond shore. Pond water blocks movement. Moss the frog lives in the fern marsh, can choose to catch insects, and can play by the pond.

Choose **Follow** in a resident’s details to track them at your current zoom. Use **Stop following**, drag the map, or press a pan key to take over. Note history records when a villager has read a letter. Pip can choose the far-bank lookout on an afternoon tick. The journal records his arrival.

## Resident inventory

Each resident has five item slots, with a per-item stack limit. **Clover sprig** can be eaten by a hungry Pip, and Grum carries the ridge stone he quarries. Hover a slot square for item names, quantities, and use rules.

## Model settings

Resident thoughts and purposeful actions come from the configured local or cloud inference source. Model replies are proposals that the simulation validates against current world state. When no source is available, the game reports that state and does not invent resident decisions. The game remains usable offline for visitor controls, observation, world management, and saves. The garden, meeting stump, shared food, and western trail provide places for residents to visit and interact with when inference is available.

| Mode | Chat completions URL | Model | Default interval |
| --- | --- | --- | --- |
| Local model | `http://127.0.0.1:11434/v1/chat/completions` for Ollama | The exact name shown by `ollama list` | 15 seconds |
| Cloud API | The provider’s HTTPS chat completions URL | A model that supports Chat Completions with text output | 120 seconds |

Choose **Local model** in Settings to use the starter model `qwen3:4b-instruct-2507-q4_K_M`. A blank Model field uses the displayed default. Enter a different installed model to override it, and set the chat completions URL for your running Ollama server. A six-resident local Qwen batch produced six validated actions and thoughts.

On Kevin’s PC, the installed models are in `F:\ollama\models`. Run the following in PowerShell to start a local server on the port used for verification. Leave the window open while playing.

```powershell
$env:OLLAMA_MODELS = 'F:\ollama\models'
$env:OLLAMA_HOST = '127.0.0.1:11439'
$env:OLLAMA_CONTEXT_LENGTH = '8192'   # the nine-resident request exceeds the 4096 default
ollama serve
```

For this server, enter `http://127.0.0.1:11439/v1/chat/completions` in Settings.

Each configured interval batches waiting residents into one request. An accepted action includes travel, interaction and time at the destination. The resident then waits for the next tick with the result in memory. Each resident’s context includes current activity, needs, nearby landmarks and neighbors, recent memories, and offered actions. Replies can update thoughts and propose actions; the simulation validates proposals before changing behavior. Requests only run while the game is open. Turn on note sharing in Settings to include the latest letter a resident has read in their own context. On Windows, you can choose **Remember key in Credential Manager**; otherwise the key lasts for the current app session. Keys are never stored in settings or world saves.

### Fast action chooser (Decider 2B)

A small local model can pick residents' actions and goals in about 0.2 s, while the thought model above writes only the thoughts. To use it:

1. Start the chooser server (llama.cpp's `llama-server` with Decider 2B Q4_K_M from `F:\GnomeWorld\models\decision\`, on port 11440, all layers on the GPU, logs in `.development\chooser\`):

   ```powershell
   powershell -NoProfile -File tools/start_chooser.ps1
   ```

2. In Settings, tick **Fast chooser: Picks actions**. The URL defaults to `http://127.0.0.1:11440` (loopback only). **Chooser picks: Varied** draws from the chooser's probabilities so residents differ; **Most likely** always takes the top option. **Time between choices** (default 3 seconds) is how often one waiting resident gets a decision.
3. Keep the thought model (Local model, Qwen3 4B) on for thoughts. Without it residents still move but do not think aloud.
4. Stop the server with `powershell -NoProfile -File tools/stop_chooser.ps1`.

Every pick is validated by the world like a model reply. If the chooser server is not running, residents get no chooser decisions (the status line says so); turn the chooser off to go back to the model choosing and writing in one request. The latest chooser prompt and result are in `user://inference-traces/chooser-latest.txt`. Design notes: [docs/knowledge/system1-chooser.md](docs/knowledge/system1-chooser.md).

## Verify

Run these from the project directory using the Godot console executable. To keep verification separate from your regular save, set `APPDATA` to a writable scratch directory for the Godot process. Example: `$env:APPDATA = (New-Item -ItemType Directory -Force $env:TEMP\gnome-test).FullName`.

```powershell
godot --headless --path . --import
godot --headless --path . --script res://tests/glade_smoke.gd
```

To run the whole suite, use `tools/run_smoke.ps1`. It runs tests in parallel (`-Jobs`, default 4), kills any test that hangs (`-TimeoutSeconds`, default 240) and writes logs to `.development/smoke-logs`. Add `-Snapshot` to test a copy of the working tree, so you can keep editing while it runs; `-Filter <text>` runs only matching tests.

```powershell
powershell -File tools/run_smoke.ps1 -Snapshot -Jobs 6
```

Pass `-- <chat-completions-url> <model-id>` to the Godot smoke script to exercise a loopback model. The smoke script uses a disposable save directory.

[Design brief](docs/BRIEF.md) · [TODO](TODO.md) · [Sprite generator](SpriteGenerator/README.md) · [Project knowledge](docs/knowledge/README.md)

`start-chooser-game.cmd` starts Ollama with the Qwen thought writer, the Decider chooser server and then the game. Turn on "Fast chooser" once in Settings; the dev tools panel shows the thought writer and chooser status separately.
