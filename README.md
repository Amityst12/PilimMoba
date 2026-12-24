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

---

## 🎮 Controls & Hotkeys

| Action | Input | Description |
| :--- | :--- | :--- |
| **Move / Attack** | `Right Click` | Smart click-to-move pathfinding or basic attack target |
| **Attack-Move** | `A + Left Click` | Attack-move towards destination |
| **Stop Movement** | `S` | Immediately halt movement and combat |
| **Dance and Taunt** | `T` | Your hero dances on the spot and says his taunt |
| **Recall** | `B` | 8-second channel to return to base fountain |
| **Abilities (Q, W, E, R)** | `Q`, `W`, `E`, `R` | Hold to aim indicator, release to cast. `Right Click` while aiming cancels |
| **Rank Up Ability** | `Ctrl + Q/W/E/R` | Level up abilities when skill points are available (or click `+` on HUD) |
| **Item Shop** | `P` | Open/close base item shop |
| **Scoreboard** | `Tab` | View player stats, KDA, items, and CS |
| **Smart Pings** | `G` / `V` / `Alt + Click` | Alert, Danger, On My Way, and Assist pings with 3D beacons and minimap radar |
| **Camera Lock** | `Y` | Toggle camera lock to your champion |
| **Center Camera** | `Space` | Snap camera back to your champion |
| **Settings / Menu** | `Escape` | In-game pause & settings (audio, 16:9 resolutions, display modes) |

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

## 🌲 Map & Arena Features

- **Neutral Jungle Camps**:
  - **Blue Buff Golem**: Slaying grants *Crest of Insight* (+MP5 & 20% Cooldown Reduction).
  - **Red Buff Bramble**: Slaying grants *Crest of Cinders* (Basic attacks apply true damage burn & slow).
  - **Rift Behemoth (Epic River Boss)**: 4,200 HP epic monster granting team-wide +15% AD, +20% AP, and 300 gold.
- **Tall Grass / Bushes**: Conceals champions from enemy vision. Stepping into the same brush or attacking reveals stealth.
- **Structures**: Defensive Turrets with attack prioritization and Nexus structures.
- **Minion Waves**: Two rows of melee and caster minions that meet across the whole bridge. Every third wave (later every wave) is led by a **War Elephant** that draws the fire of towers and breaks them.
- **Soft Collision**: Units make room for each other. Minions step aside for a walking hero, heroes walk around each other.
- **Siege Time**: From minute 10 on towers and Nexus take more damage every minute, so matches come to an end.
- **Adaptive 16:9 Display**: Strict 16:9 aspect ratio preservation across all screen sizes with static resolution presets (720p, 768p, 900p, 1080p, 2K).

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
