# ⚔️ Pilim MOBA

A small ARAM MOBA for a group of friends: one snowy bridge, eleven heroes who are the friends themselves, and bots for whoever is missing. Built in **Godot 4.7** with typed GDScript and an authoritative host.

![Pilim MOBA](assets/ui/logo.png)

---

## 🚀 How to Run & Play

### Option 1: Just play
1. Download **[PilimMoba-Setup.exe](https://github.com/Amityst12/PilimMoba/releases/latest/download/PilimMoba-Setup.exe)** and double-click it. If Windows warns you, choose **More info** and **Run anyway**.
2. Press the one big button. It fetches the game, puts an icon on the desktop and starts it, and it brings the game up to date whenever something newer is out.

Without installing anything: download the newest `PilimMoba-<version>.zip` from the [releases](https://github.com/Amityst12/PilimMoba/releases), unpack the whole folder and double-click **`PilimMoba.exe`**.

To make both files yourself, run `python tools/build_game.py`; they land in `build/`. Every release needs both: the installer fetches the zip.

### From the project
1. Put **[Godot 4.7](https://godotengine.org/download)** (`Godot_v4.7.2-stable_win64.exe`) into the project folder.
2. Run `Play_Game.bat`, or `Open_In_Editor.bat` to change things.

### Option 2: Playing Multiplayer With a Friend 🌐

Pilim MOBA supports seamless online and local multiplayer:

#### 1. On Local Network (Same Wi-Fi / LAN):
1. **Host**: Open the game -> Click **HOST A GAME** (default port: `7777`).
2. The lobby will display your local IP address (e.g. `192.168.1.X`).
3. **Friend**: Open the game -> Enter the Host's IP address -> Click **JOIN**.
4. Both of you choose heroes and teams, add bots if you like, and click **START THE MATCH**!

#### 2. Over the Internet (Remote Friends):
- Use a virtual LAN tool like **[Radmin VPN](https://www.radmin-vpn.com/)** or **Hamachi** (recommended, zero-configuration):
  - Join the same virtual room.
  - Host starts the game.
  - Friend enters the Host's virtual IP (e.g., from Radmin) and clicks **JOIN**.
- Or forward port **`7777 UDP`** on the host's router and connect via public IP.

#### 3. A Server of Its Own (nobody has to stay behind as the host):
- Main menu -> **SERVER** -> **START THE SERVER**. It goes on after you close the game; friends come and go as they like.
- The window shows the addresses to pass on. **OPEN** asks your router to let the port in for twelve hours (UPnP); if it does not do that, forward `7777 UDP` by hand or use a virtual network as above.
- Whoever has been there longest **leads** the lobby: chooses the mode, adds bots, starts the match, takes everybody back afterwards. The match starts only when everybody else has pressed **READY**.
- **Random** in the row of heroes: the match itself brings a hero, if possible one that nobody else has taken.
- A match that everybody has left ends after a minute, an empty server closes after two hours.
- Without the window, for example on another computer: `PilimMoba.exe --headless -- --dedicated --port=7777 --stay` (`--stay`: never closes by itself, `--hidden`: is not found by the main menus in the same network).

Games and servers in the same network appear in the main menu by themselves: one click and you are in.

---

## 🎮 Controls & Hotkeys

Every key can be changed: **CONTROLS** in the main menu, or the settings during a match. These are the usual ones:

| Action | Key | |
| :--- | :--- | :--- |
| **Move / Attack** | `Right Click` | Walks there, or attacks whoever is under the cursor |
| **Attack on the way** | `A` | Walks to the cursor and attacks whatever it meets, first of all the enemy next to the click |
| **Stop** | `S` | |
| **Abilities** | `Q` `W` `E` `R` | Hold to aim, let go to cast, `Right Click` cancels. With **quick cast** in the settings they fire at once, and `Shift` still aims |
| **Learn an ability** | `Ctrl + Q/W/E/R` | Or the `+` above it |
| **Hero spells** | `D` `F` | Flash, Snowball, Stampede, Warm Tea, Barrier, Ignite, Exhaust or Shake It Off: two of them are chosen in the lobby |
| **Items** | `1` to `6` | Uses an item that has something to use. Drag an item onto another place to give it another key |
| **Shop** | `P` | Open in your own base and while you are down. Ready-made builds for every hero. `Ctrl + Z` takes back what was bought or sold, until the hero leaves the base, uses an item or fights |
| **Augments** | `1` `2` `3`, `C` | Chooses a card, `C` hides and shows them |
| **Signals** | `G` | A tap calls the team, held it opens a wheel with six signals. `V` warns of danger |
| **Dance and stickers** | `T` | A tap lets the hero dance, held it opens a wheel with eight stickers |
| **Feed a pilon** | `H` | Throws a peanut to the nearest of the little mammoths |
| **Chat** | `Enter` | |
| **Score** | `Tab` | As long as it is held. Rest the mouse on an item, augment or hero spell to read what it does |
| **Camera** | `Y`, `Space` | `Y` locks it to the hero or sets it free. The free camera goes where the mouse pushes the edge of the window, and the middle button pulls it; `Space` goes back to the hero |
| **Menu** | `Escape` | |

---

## 🎙️ Your Own Voices

Every hero can speak with the voice of the friend he is: when he is picked, on a kill, a killing spree, his ultimate, a death, a taunt and a victory.

1. In the main menu choose **VOICES**, then your hero.
2. Press **RECORD** beside a moment, say your line, press **STOP**. The game cuts the silence, evens out the loudness and plays it back.
3. So far only your own game speaks it. **SEND** asks for the approval: the line travels with the next lobby, also through a server or another friend, until it meets the one who approves (he finds it under **VOICES > TO APPROVE**).
4. After a yes everybody gets the line by himself, lobby by lobby. After a no you see it in the booth and can record another one.

An approved line carries a digital seal, and no game takes over a line without one. The key for it lies only on the computer of the one who approves (`voice_approver.key` in the user folder of the game): keep a copy of it, and never share it. `tools/make_voice_key.gd` makes a new pair for a game of your own.

Voice messages from a phone work too: `python tools/convert_voices.py amit kill message.ogg` (needs ffmpeg). Recordings are never part of this repository.

---

## 🔊 Sounds

Every hero has its own sounds: Amit plays an electric guitar, Yakir opens a can, Nissim blows a whistle, Oran starts the engines of an elephant, Rotem whistles for his rabbit, Luria knocks with a plastic chair, DuckDuck screams REPORT! down the whole lane (record your own ultimate line for him and it replaces the built-in one), and the war elephants trumpet with the voice of a real elephant. The recordings are public domain (CC0); the list is in [assets/audio/CREDITS.md](assets/audio/CREDITS.md). `tools/pack_sfx.py` mixes them again.

## 🛡️ The Champions

| Champion | Title | Role |
| :--- | :--- | :--- |
| **Erez** | The Beast Vanguard | Fighter |
| **Stephen** | The Radiant Spirit | Support |
| **Amit** | The Maestro of Stances | Fighter (mid-range) |
| **Nissim** | Everyone's Dad | Mage |
| **Rogo** | The Heavy Smasher | Tank |
| **Yakir** | The Refreshment Specialist | Mage |
| **Edgy** | The Graceful Vanguard | Tank |
| **DuckDuck** | The Darkest Duck | Tank |
| **Oran** | The Elephant in Charge | Support |
| **Rotem** | The Lemon Porcupine | Marksman |
| **Luria** | The Plastic Chair | Assassin |

---

## 🎲 Modes

- **Mayhem**: the bridge with **augments**. At levels 3, 7, 11 and 15 everybody gets three cards of the same tier and picks one, in the own base or while down. There are 75 of them: plain ones, wild ones, twenty-two that belong to one hero alone and change one of his abilities, and quests that pay off when their goal is reached. Every card can be swapped for another one once.
- **Stampede**: everything faster, elephants everywhere, over in less than ten minutes.
- **ARAM**: the bridge without cards.

## 🌲 The Bridge

- **Two towers and a Nexus** on each side. Until minute 7 towers are harder to break, from minute 10 on they take more damage every minute and from minute 13 on the cold cracks them, so every match comes to an end. Their shots get stronger from one to the next and ignore part of the armour: nobody survives long under a tower without minions.
- **You see what your team sees**: around its heroes, minions and buildings. The rest of the bridge lies in the dark, on the map as well, and nobody can aim at an enemy there (`--no-fog` turns the light on for tests).
- **Minions** meet in the middle every half minute. Every third wave, and later every wave, is led by a **war elephant** that draws the fire of the towers and breaks them.
- **Health relics** lie beside the way and come back after a while. **Tall grass** hides whoever stands in it.
- **Whoever is behind** learns more from bringing down a hero of a higher level, and ending a long streak pays well.
- **Golden peanuts** rain between the two armies every few minutes (not in ARAM): gold, health and mana for whoever gets there first.
- **Pilons**, little mammoths, stroll about. Feed one and it follows you; feed it too much and see what happens. It is only for fun.
- **A thin line** around every hero tells heroes from minions: green is you, blue your friends, red the enemies. It can be thinner, stronger or off in the settings.
- **Four falls in a row** to the same hero make that hero your **nemesis**. Getting even is announced to everybody and brings 150 gold.
- **Whoever loses the connection** can come back into the running match and gets the own hero back. Nobody else can come in until the match is over.

## 🏆 Your Record

Everything here stays on your computer and gives no advantage in a match. All heroes are free from the start.

- **Mastery 1 to 10** for every hero, shown in the lobby, on the loading screen and when you dance.
- **28 trophies** and a collection of all augments you have tried and won with.
- **Four looks** for every hero.
- **At the end of a match** everybody gets a title for what they did best, and has one **peanut** to give to whoever deserves it. Then there are graphs, your progress, and ONE MORE MATCH.

---

## 🌐 How It Works

- **The host decides everything.** The simulation (`game/Game.gd`, 60 steps a second) runs on the host or on the dedicated server only. A guest sends wishes (`cmd_move`, `cmd_cast`, `cmd_buy` ...), the host checks and carries them out.
- **What the others see** arrives through a `MultiplayerSynchronizer` in every hero, minion and building, and as events (`_rpc_fx`, `_rpc_ability_cast`, `_rpc_kill_feed` ...). Every screen moves its figures evenly from one state to the next.
- **Heroes are data**: `data/champions/*.tres` holds the numbers, abilities and builds of every hero. The kinds of abilities (cone, dash, beam, area ...) are in `core/abilities/`, everything that needs more than numbers in `core/perks/` (augments, items, passives).
- **Everything visual is a side effect**: `vfx/`, `ui/`, the sounds and the camera only listen. That is why the whole game also runs without a window.

| Folder | What is in it |
| :--- | :--- |
| `autoload/` | Network, settings, sounds, music, voices |
| `core/` | Rules and numbers, items, augments, records |
| `game/` | The match, the bridge, bots, the camera, who sees what, the replay |
| `entities/` | Heroes, minions, towers, projectiles, areas |
| `ui/`, `vfx/` | Screens and effects |
| `assets/`, `data/` | Models, textures, sounds, hero files |
| `tools/` | Makes models (Blender), pictures, sounds and the zip |
| `tests/` | See below |

## 🧪 Tests

All of them run without a window and end by themselves. `Godot` stands for the engine in the project folder; add `--audio-driver Dummy` to keep it quiet.

| Command | What it does |
| :--- | :--- |
| `Godot --headless --path . -- --autotest` | A quick walk through every part of the game |
| `Godot --headless --fixed-fps 60 --path . -- --autotest --perk-test` | More than 2,000 checks of abilities, items and augments. `--only=towers,sight` runs some of them, `--part=2/6` the second of six shares that can run at the same time; `--only=duels` prints how long heroes need to bring each other down |
| `Godot --headless --fixed-fps 60 --path . -- --bot-match --seed=1 --minutes=16` | Bots play a whole match and print a report; `--mode=stampede` or `--mode=aram` for the other modes |
| `tests/VoiceProbe.gd` (its head says how) | Four copies pass voice lines on, one of them with forged ones |
| `Godot --headless --path . -- --host --guest-probe` and `-- --join=127.0.0.1 --guest-probe` | A host and a guest who check each other |
| `tests/MirrorProbe.gd` (its head says how), then `python tools/mirror.py <folder>` | Host and guest do the same things; whatever one of them does not see, hear or work out like the other is listed |
| `python tools/slow_line.py 7788 7777 40 10 1` | A bad connection (40 ms, 10 ms jitter, 1 % loss) between a host and guests who join port 7788 |
| `Godot --path . -- --visual-shots=<folder> --shot-list=mid,combat,line` | Takes pictures and measures the frame rate |
| `Godot --path . -- --ui-audit=<folder>` | Takes a picture of every screen and looks for anything outside of it |

Useful for all of them: `--no-fog` lights up the whole bridge, `--no-rain` keeps the peanuts away, `--hidden` hides a test host from the main menus in the same network.
