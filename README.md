# ⚔️ Pilim MOBA

A small ARAM MOBA for a group of friends: one snowy bridge, eight heroes who are the friends themselves, and bots for whoever is missing. Built in **Godot 4.7** with typed GDScript and an authoritative host.

![Pilim MOBA](assets/ui/logo.png)

---

## 🚀 How to Run & Play

### Option 1: Just play
1. Get `PilimMoba-<version>.zip` from a friend and unpack the whole folder.
2. Double-click **`PilimMoba.exe`**. If Windows warns you, choose **More info** and **Run anyway**.

Nothing has to be installed. To make that zip yourself, run `python tools/build_game.py`; it lands in `build/`.

### From the project
1. Put **[Godot 4.7](https://godotengine.org/download)** (`Godot_v4.7.2-stable_win64.exe`) into the project folder.
2. Run `Play_Game.bat`, or `Open_In_Editor.bat` to change things.

### Option 2: Playing Multiplayer With a Friend 🌐

Pilim MOBA supports seamless online and local multiplayer:

#### 1. On Local Network (Same Wi-Fi / LAN):
1. **Host**: Open the game -> Click **HOST A GAME** (default port: `7777`).
2. The lobby will display your local IP address (e.g. `192.168.1.X`).
3. **Friend**: Open the game -> Enter the Host's IP address -> Click **JOIN**.
4. Both choose your champions and teams, add bots if desired, and click **START THE MATCH**!

#### 2. Over the Internet (Remote Friends):
- Use a virtual LAN tool like **[Radmin VPN](https://www.radmin-vpn.com/)** or **Hamachi** (recommended, zero-configuration):
  - Join the same virtual room.
  - Host starts the game.
  - Friend enters the Host's virtual IP (e.g., from Radmin) and clicks **JOIN**.
- Or forward port **`7777 UDP`** on the host's router and connect via public IP.

#### 3. A Server of Its Own (nobody has to stay behind as the host):
- Main menu -> **SERVER** -> **START THE SERVER**. It goes on after you close the game; friends come and go as they like.
- The window shows the addresses to pass on. **OPEN** asks your router to let the port in for twelve hours (UPnP); if it does not do that, forward `7777 UDP` by hand or use a virtual network as above.
- Whoever has been there longest **leads** the lobby: chooses the mode, adds bots, starts the match, takes everybody back afterwards.
- A match that everybody has left ends after a minute, an empty server closes after two hours.
- Without the window, for example on another computer: `PilimMoba.exe --headless -- --dedicated --port=7777 --stay` (`--stay`: never closes by itself, `--hidden`: is not found by the main menus in the same network).

Games and servers in the same network appear in the main menu by themselves: one click and you are in.

---

## 🎮 Controls & Hotkeys

Every key can be changed: **CONTROLS** in the main menu, or the settings during a match. These are the usual ones:

| Action | Key | |
| :--- | :--- | :--- |
| **Move / Attack** | `Right Click` | Walks there, or attacks whoever is under the cursor |
| **Attack on the way** | `A` | Walks to the cursor and attacks whatever it meets |
| **Stop** | `S` | |
| **Abilities** | `Q` `W` `E` `R` | Hold to aim, let go to cast, `Right Click` cancels. With **quick cast** in the settings they fire at once, and `Shift` still aims |
| **Learn an ability** | `Ctrl + Q/W/E/R` | Or the `+` above it |
| **Hero spells** | `D` `F` | Flash, Snowball, Ghost, Heal, Barrier, Ignite, Exhaust or Cleanse: two of them are chosen in the lobby |
| **Items** | `1` to `6` | Uses an item that has something to use |
| **Shop** | `P` | Open to everybody at the fountain and after a fall. Ready-made builds for every hero |
| **Augments** | `1` `2` `3`, `C` | Chooses a card, `C` hides and shows them |
| **Signals** | `G` | A tap calls the team, held it opens a wheel with six signals. `V` warns of danger |
| **Dance and stickers** | `T` | A tap lets the hero dance, held it opens a wheel with eight stickers |
| **Chat** | `Enter` | |
| **Score** | `Tab` | |
| **Camera** | `Y`, `Space` | Locks it to the hero, or jumps back to him |
| **Menu** | `Escape` | |

---

## 🎙️ Your Own Voices

Every hero can speak with the voice of the friend he is: when he is picked, on a kill, a killing spree, his ultimate, a death, a taunt and a victory.

1. In the main menu choose **VOICES**, then your hero.
2. Press **RECORD** beside a moment, say your line, press **STOP**. The game cuts the silence, evens out the loudness and plays it back.
3. That is all: whoever meets in a lobby gets the newest recordings of everybody by himself.

Voice messages from a phone work too: `python tools/convert_voices.py amit kill message.ogg` (needs ffmpeg). Recordings are never part of this repository.

---

## 🔊 Sounds

Every hero has its own sounds: Amit plays an electric guitar, Yakir opens a can, Nissim blows a whistle, DuckDuck screams REPORT! down the whole lane (record your own ultimate line for him and it replaces the built-in one), and the war elephants trumpet with the voice of a real elephant. The recordings are public domain (CC0); the list is in [assets/audio/CREDITS.md](assets/audio/CREDITS.md). `tools/pack_sfx.py` mixes them again.

## 🛡️ The Champions

| Champion | Title | Role |
| :--- | :--- | :--- |
| **Erez** | The Beast Vanguard | Fighter |
| **Stephen** | The Radiant Spirit | Support |
| **Amit** | The Maestro of Stances | Fighter |
| **Nissim** | Everyone's Dad | Mage |
| **Rogo** | The Heavy Smasher | Tank |
| **Yakir** | The Refreshment Specialist | Support |
| **Edgy** | The Graceful Vanguard | Tank |
| **DuckDuck** | The Darkest Duck | Tank |

---

## 🎲 Modes

- **Mayhem**: the bridge with **augments**. At levels 3, 7, 11 and 15 everybody gets three cards of the same tier and picks one, before leaving the base or while down. There are 69 of them: plain ones, wild ones, sixteen that belong to one hero alone and change one of his abilities, and quests that pay off when their goal is reached. Every card can be swapped for another one once.
- **Stampede**: everything faster, elephants everywhere, over in about eight minutes.
- **ARAM**: the bridge without cards.

## 🌲 The Bridge

- **Two towers and a Nexus** on each side. Until minute 7 towers are harder to break, from minute 13 on they take more damage every minute, so every match comes to an end. Their shots get stronger from one to the next and ignore part of the armour: nobody survives long under a tower without minions.
- **You see what your team sees**: around its heroes, minions and buildings. The rest of the bridge lies in the dark, on the map as well, and nobody can aim at an enemy there (`--no-fog` turns the light on for tests).
- **Minions** meet in the middle every half minute. Every third wave, and later every wave, is led by a **war elephant** that draws the fire of the towers and breaks them.
- **Health relics** lie beside the way and come back after a while. **Tall grass** hides whoever stands in it.
- **The team that is behind** gets a little more gold, and ending a long streak pays well.
- **Four falls in a row** to the same hero make that hero your **nemesis**. Getting even is announced to everybody and brings 150 gold.
- **Whoever loses the connection** can come back into the running match and gets the own hero back. Friends who are late can take over a bot.

## 🏆 Your Record

Everything here stays on your computer and gives no advantage in a match. All heroes are free from the start.

- **Mastery 1 to 10** for every hero, shown in the lobby, on the loading screen and when you dance.
- **26 trophies** and a collection of all augments you have tried and won with.
- **Four looks** for every hero.
- **At the end of a match** everybody gets a title for what they did best, and has one **peanut** to give to whoever deserves it. Then there are graphs, your progress, and ONE MORE MATCH.

---

## 🌐 Networking Architecture

1. **Host as Authoritative Server (`peer_id == 1`)**:
   - The host maintains the simulation state (player positions, collision, health/mana, cooldown validation, spell entity spawning).
2. **Client Inputs via RPC**:
   - Right-click movement requests are sent via `@rpc("any_peer", "call_local", "reliable") func request_move(target_pos)`.
   - Ability cast requests are sent via `@rpc("any_peer", "call_local", "reliable") func request_cast_ability(slot, target_pos)`.
3. **Replication via Godot 4 Nodes**:
   - **`MultiplayerSpawner`**: Automatically synchronizes instantiation of player champions (`Player.tscn`) and spell projectiles/effects (`ProjectileQ.tscn`, `GroundAoEE.tscn`, `UltimateBeamR.tscn`).
   - **`MultiplayerSynchronizer`**: Continuously replicates `position`, `rotation`, `current_health`, and `current_mana`.

---

## ⚡ How to Add a New Ability

1. Create a script extending `Ability.gd` (e.g. `scripts/abilities/AbilityHeal.gd`):
   ```gdscript
   class_name AbilityHeal
   extends Ability

   func _init() -> void:
       id = "W"
       ability_name = "Restoration"
       cooldown = 8.0
       mana_cost = 45.0
       icon_color = Color(0.2, 0.9, 0.3)

   func execute(caster: CharacterBody3D, target_pos: Vector3) -> void:
       if caster.has_method("heal"):
           caster.heal(120.0)
   ```
2. In `AbilityHolder.gd` (or in the Inspector on `Player.tscn`), assign your custom ability resource to any slot (`ability_q`, `ability_w`, `ability_e`, `ability_r`).
3. The HUD and networking will automatically detect and bind the new ability name, cooldown, mana cost, and color!

---

## 🚀 How to Run & Test Multiplayer

### In the Godot 4 Editor:
1. Open Godot 4 and import/open the project in `PilimMoba`.
2. Under **Debug** in the top menu, click **Run Multiple Instances** -> Select **2 Instances**.
3. Press **F5** (Run Project).
4. On **Window 1**: Click **Host Game (Port 7777)**. A Blue champion will spawn at the Blue base (`-14, 0, 0`).
5. On **Window 2**: Keep `127.0.0.1` and click **Join Game**. A Red champion will spawn at the Red base (`14, 0, 0`).
6. Right-click to move around the arena. Press **Q**, **W**, **E**, and **R** to fire abilities at each other and test damage, slow, dash, and cooldown timers!
