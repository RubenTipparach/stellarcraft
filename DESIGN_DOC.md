# StellarCraft - Picotron RTS Game Design Document

## Overview
StellarCraft is a single-player isometric real-time strategy game inspired by StarCraft, built for Picotron. The game features resource gathering, base building, unit production, and combat against AI opponents.

---

## 1. Core Architecture

### 1.1 Game States
```
GAME_STATES:
- MENU        : Main menu, campaign selection
- LOADING     : Map/asset loading
- PLAYING     : Active gameplay
- PAUSED      : Game paused
- VICTORY     : Win condition met
- DEFEAT      : Loss condition met
```

### 1.2 Core Systems
| System | Responsibility |
|--------|---------------|
| `GameManager` | State machine, main loop, win/lose conditions |
| `MapManager` | Tile data, fog of war, pathfinding grid |
| `EntityManager` | All units/buildings, spatial queries |
| `SelectionManager` | Player selection, command dispatch |
| `ResourceManager` | Player resources (minerals, gas) |
| `UIManager` | HUD, minimap, build menus |
| `AIManager` | Enemy decision making, build orders |
| `SpriteGenerator` | Procedural sprite creation |

---

## 2. Isometric Rendering

### 2.1 Coordinate System
```
World Space (x, y) -> Screen Space (sx, sy)

TILE_WIDTH = 32
TILE_HEIGHT = 16

function world_to_screen(x, y)
    sx = (x - y) * (TILE_WIDTH / 2) + SCREEN_CENTER_X
    sy = (x + y) * (TILE_HEIGHT / 2) + SCREEN_OFFSET_Y
    return sx, sy
end

function screen_to_world(sx, sy)
    sx = sx - SCREEN_CENTER_X
    sy = sy - SCREEN_OFFSET_Y
    x = (sx / (TILE_WIDTH/2) + sy / (TILE_HEIGHT/2)) / 2
    y = (sy / (TILE_HEIGHT/2) - sx / (TILE_WIDTH/2)) / 2
    return floor(x), floor(y)
end
```

### 2.2 Depth Sorting
- Entities sorted by (y + x) for correct overlap
- Buildings have height offset for multi-tile footprints
- Flying units render in separate layer above ground

### 2.3 Camera System
- Scrollable viewport with arrow keys / edge panning
- Minimap click-to-jump
- Bounded to map edges

---

## 3. Resource System

### 3.1 Resource Types
| Resource | Icon | Gather Rate | Max Carry |
|----------|------|-------------|-----------|
| Minerals | Blue crystal | 5/trip | 8 |
| Vespene Gas | Green geyser | 4/trip | 8 |

### 3.2 Resource Nodes
```lua
ResourceNode = {
    type = "minerals" | "gas",
    amount = 1500,        -- Total harvestable
    max_harvesters = 3,   -- Simultaneous workers
    position = {x, y},
    depleted = false
}
```

### 3.3 Economy Loop
1. Worker moves to resource node
2. Worker harvests (2 second gather time)
3. Worker returns to nearest base
4. Resources added to player stockpile
5. Repeat until node depleted

---

## 4. Entity System

### 4.1 Base Entity Class
```lua
Entity = {
    id = unique_id,
    owner = player_id,      -- 0=player, 1+=enemies
    type = "unit" | "building" | "resource",

    -- Position
    x = 0, y = 0,
    target_x = nil, target_y = nil,

    -- Stats
    hp = 100,
    hp_max = 100,
    armor = 0,

    -- State
    state = "idle",
    command_queue = {},

    -- Rendering
    sprite_id = 0,
    frame = 0,
    direction = 0,          -- 0-7 for 8 directions
    selected = false
}
```

### 4.2 Unit Types

#### Workers
| Unit | HP | Speed | Cost | Abilities |
|------|-----|-------|------|-----------|
| SCV | 60 | 2.5 | 50 min | Gather, Build, Repair |

#### Combat Units
| Unit | HP | Damage | Range | Speed | Cost | Tech Req |
|------|-----|--------|-------|-------|------|----------|
| Marine | 40 | 6 | 4 | 2.5 | 50 min | Barracks |
| Firebat | 50 | 8x2 | 1 | 2.0 | 50/25 | Barracks + Academy |
| Medic | 60 | 0 (heal) | 2 | 2.5 | 50/25 | Barracks + Academy |
| Vulture | 80 | 20 | 5 | 4.0 | 75 min | Factory |
| Tank | 150 | 30/70* | 7/12* | 1.5 | 150/100 | Factory + Machine Shop |
| Goliath | 125 | 12/20 | 5/8 | 2.0 | 100/50 | Factory + Armory |
| Wraith | 120 | 8/20 | 5 | 5.0 | 150/100 | Starport |
| Battlecruiser | 500 | 25 | 6 | 1.5 | 400/300 | Starport + Physics Lab |

*Tank has siege mode with different stats

#### Unit States
```
UNIT_STATES:
- idle          : Standing still
- moving        : Pathfinding to target
- attacking     : In combat
- gathering     : Harvesting resources
- returning     : Bringing resources back
- building      : Constructing structure
- repairing     : Fixing damaged building
- holding       : Hold position (attack only)
- patrolling    : Moving between waypoints
```

### 4.3 Building Types

#### Resource Buildings
| Building | HP | Cost | Build Time | Function |
|----------|-----|------|------------|----------|
| Command Center | 1500 | 400 min | 100s | Main base, trains SCVs |
| Refinery | 500 | 100 min | 40s | Enables gas harvesting |
| Supply Depot | 500 | 100 min | 30s | +8 supply |

#### Production Buildings
| Building | HP | Cost | Build Time | Produces | Requires |
|----------|-----|------|------------|----------|----------|
| Barracks | 1000 | 150 min | 60s | Infantry | - |
| Factory | 1250 | 200/100 | 80s | Vehicles | Barracks |
| Starport | 1300 | 150/100 | 70s | Air units | Factory |

#### Tech Buildings
| Building | HP | Cost | Build Time | Function | Requires |
|----------|-----|------|------------|----------|----------|
| Academy | 600 | 150 min | 50s | Unlocks Firebat/Medic | Barracks |
| Engineering Bay | 850 | 125 min | 35s | Infantry upgrades | - |
| Armory | 750 | 100/50 | 40s | Vehicle/air upgrades | Factory |
| Machine Shop | 750 | 50/50 | 40s | Tank siege, vulture mines | Factory addon |
| Control Tower | 500 | 50/50 | 40s | Wraith cloak | Starport addon |
| Science Facility | 850 | 100/150 | 60s | Advanced tech | Starport |
| Physics Lab | 600 | 50/50 | 40s | Battlecruiser Yamato | Science Facility addon |

#### Defense Buildings
| Building | HP | Damage | Range | Cost |
|----------|-----|--------|-------|------|
| Bunker | 350 | - | - | 100 min |
| Missile Turret | 200 | 20 | 7 | 75 min |

### 4.4 Building Footprints
```lua
FOOTPRINTS = {
    command_center = {w=4, h=3},
    barracks = {w=3, h=2},
    factory = {w=3, h=2},
    starport = {w=3, h=2},
    supply_depot = {w=2, h=2},
    refinery = {w=3, h=2},
    bunker = {w=2, h=2},
    turret = {w=2, h=2},
    academy = {w=3, h=2},
    engineering_bay = {w=3, h=2},
    armory = {w=3, h=2},
    science_facility = {w=3, h=2},
    addon = {w=2, h=2}  -- Attaches to parent
}
```

---

## 5. Tech Tree & Research

### 5.1 Research Upgrades
```lua
UPGRADES = {
    -- Engineering Bay
    infantry_weapons_1 = {cost={100,100}, time=100, effect="infantry +1 damage"},
    infantry_weapons_2 = {cost={175,175}, time=120, requires="infantry_weapons_1"},
    infantry_weapons_3 = {cost={250,250}, time=140, requires="infantry_weapons_2"},
    infantry_armor_1 = {cost={100,100}, time=100},
    infantry_armor_2 = {cost={175,175}, time=120},
    infantry_armor_3 = {cost={250,250}, time=140},

    -- Armory
    vehicle_weapons_1 = {cost={100,100}, time=100},
    vehicle_plating_1 = {cost={100,100}, time=100},
    ship_weapons_1 = {cost={100,100}, time=100},
    ship_plating_1 = {cost={100,100}, time=100},

    -- Academy
    stim_pack = {cost={100,100}, time=80, effect="Marine/Firebat ability"},
    u238_shells = {cost={150,150}, time=80, effect="Marine +1 range"},

    -- Machine Shop
    siege_tech = {cost={150,150}, time=80, effect="Tank siege mode"},
    spider_mines = {cost={100,100}, time=60, effect="Vulture mines"},

    -- Control Tower
    cloaking_field = {cost={150,150}, time=100, effect="Wraith cloak"},

    -- Physics Lab
    yamato_cannon = {cost={100,100}, time=100, effect="BC ability"}
}
```

### 5.2 Build Dependencies Graph
```
Command Center
    |
    +-- Supply Depot
    |
    +-- Refinery
    |
    +-- Engineering Bay
    |       +-- Infantry Upgrades
    |
    +-- Barracks
            |
            +-- Academy
            |       +-- Stim/U238
            |       +-- Firebat/Medic
            |
            +-- Factory
                    |
                    +-- Machine Shop (addon)
                    |       +-- Siege Tech
                    |       +-- Tank/Vulture
                    |
                    +-- Armory
                    |       +-- Vehicle/Air Upgrades
                    |       +-- Goliath
                    |
                    +-- Starport
                            |
                            +-- Control Tower (addon)
                            |       +-- Wraith Cloak
                            |
                            +-- Science Facility
                                    |
                                    +-- Physics Lab (addon)
                                            +-- Yamato Cannon
                                            +-- Battlecruiser
```

---

## 6. Combat System

### 6.1 Damage Calculation
```lua
function calculate_damage(attacker, defender)
    base_damage = attacker.damage

    -- Apply weapon upgrades
    base_damage = base_damage + (attacker.owner.weapon_upgrade * attacker.damage_per_upgrade)

    -- Apply armor
    armor = defender.armor + defender.owner.armor_upgrade
    final_damage = max(1, base_damage - armor)

    -- Size modifiers (optional)
    final_damage = final_damage * SIZE_MODIFIER[attacker.size][defender.size]

    return final_damage
end
```

### 6.2 Attack Mechanics
- Cooldown between attacks
- Projectile travel time for ranged
- Splash damage for certain units (Tank, Firebat)
- Air vs Ground targeting restrictions

### 6.3 Unit AI Behavior
```lua
AGGRO_RANGE = 6  -- Tiles to auto-acquire targets

function unit_combat_update(unit)
    if unit.state == "idle" or unit.state == "moving" then
        -- Check for enemies in range
        target = find_nearest_enemy(unit, AGGRO_RANGE)
        if target then
            unit.attack_target = target
            unit.state = "attacking"
        end
    elseif unit.state == "attacking" then
        if not target_valid(unit.attack_target) then
            unit.state = "idle"
            return
        end

        dist = distance(unit, unit.attack_target)
        if dist > unit.attack_range then
            -- Move closer
            move_toward(unit, unit.attack_target)
        elseif unit.attack_cooldown <= 0 then
            -- Fire!
            deal_damage(unit, unit.attack_target)
            unit.attack_cooldown = unit.attack_speed
        end
    end
end
```

---

## 7. AI System

### 7.1 AI States
```
AI_STATES:
- EARLY_GAME    : Focus on economy, basic military
- MID_GAME      : Expand, tech up, harass
- LATE_GAME     : Max army, all-in attacks
- DEFENSIVE     : Under attack, protect base
```

### 7.2 Build Order Templates
```lua
AI_BUILD_ORDERS = {
    rush = {
        "scv", "scv", "supply_depot", "scv",
        "barracks", "scv", "barracks", "marine",
        "marine", "marine", "attack"
    },

    standard = {
        "scv", "scv", "scv", "supply_depot",
        "scv", "barracks", "scv", "refinery",
        "scv", "factory", "marine", "marine",
        "tank", "expand"
    },

    turtle = {
        "scv", "scv", "supply_depot", "scv",
        "barracks", "bunker", "bunker",
        "scv", "scv", "turret", "turret"
    }
}
```

### 7.3 AI Decision Making
```lua
function ai_update(ai_player)
    -- Economy check
    if ai_player.workers < ai_player.bases * 16 then
        queue_unit(ai_player, "scv")
    end

    -- Supply check
    if ai_player.supply >= ai_player.supply_max - 2 then
        build_structure(ai_player, "supply_depot")
    end

    -- Military assessment
    threat = assess_threat(ai_player)
    army_strength = assess_army(ai_player)

    if army_strength > threat * 1.5 then
        ai_player.state = "attack"
    elseif threat > army_strength * 2 then
        ai_player.state = "defensive"
    end

    -- Execute current strategy
    execute_build_order(ai_player)
end
```

---

## 8. Pathfinding

### 8.1 A* Implementation
```lua
function find_path(start, goal, unit_size)
    open_set = PriorityQueue()
    open_set:push(start, 0)

    came_from = {}
    g_score = {[start] = 0}
    f_score = {[start] = heuristic(start, goal)}

    while not open_set:empty() do
        current = open_set:pop()

        if current == goal then
            return reconstruct_path(came_from, current)
        end

        for neighbor in get_neighbors(current, unit_size) do
            tentative_g = g_score[current] + move_cost(current, neighbor)

            if tentative_g < (g_score[neighbor] or INF) then
                came_from[neighbor] = current
                g_score[neighbor] = tentative_g
                f_score[neighbor] = tentative_g + heuristic(neighbor, goal)
                open_set:push(neighbor, f_score[neighbor])
            end
        end
    end

    return nil  -- No path found
end
```

### 8.2 Flow Fields (for large groups)
- Precompute flow field for common destinations
- Units follow field direction instead of individual paths
- Update when buildings placed/destroyed

---

## 9. Map System

### 9.1 Tile Types
```lua
TILE_TYPES = {
    GROUND = 0,      -- Walkable terrain
    WATER = 1,       -- Impassable
    CLIFF = 2,       -- High ground, blocks pathing
    RAMP = 3,        -- Connects elevations
    MINERALS = 4,    -- Resource node
    GEYSER = 5,      -- Gas resource
    CREEP = 6,       -- Zerg terrain (future)
    UNBUILDABLE = 7  -- Can walk, can't build
}
```

### 9.2 Map Data Structure
```lua
Map = {
    width = 64,
    height = 64,
    tiles = {},           -- 2D array of tile types
    elevation = {},       -- Height map for high ground
    fog = {},             -- Per-player visibility
    explored = {},        -- What's been seen

    spawn_points = {
        {x=8, y=8, player=0},
        {x=56, y=56, player=1}
    },

    resources = {
        {type="minerals", x=10, y=8, amount=1500},
        {type="minerals", x=12, y=8, amount=1500},
        {type="gas", x=6, y=10, amount=5000}
    }
}
```

### 9.3 Fog of War
```lua
function update_fog(player)
    -- Reset visible tiles
    for x=0, map.width do
        for y=0, map.height do
            fog[player][x][y] = "fog"
        end
    end

    -- Each unit/building reveals area
    for entity in player.entities do
        reveal_area(player, entity.x, entity.y, entity.sight_range)
    end
end

function reveal_area(player, cx, cy, radius)
    for x = cx-radius, cx+radius do
        for y = cy-radius, cy+radius do
            if distance(cx, cy, x, y) <= radius then
                fog[player][x][y] = "visible"
                explored[player][x][y] = true
            end
        end
    end
end
```

---

## 10. UI System

### 10.1 Screen Layout (480x270)
```
+------------------------------------------+
|  Resources: Min: 500  Gas: 200  Sup: 10/20|  <- Top bar (16px)
+------------------------------------------+
|                                     +----+|
|                                     |    ||
|         GAME VIEWPORT               |MINI||  <- Main area
|         (400 x 214)                 |MAP ||
|                                     |    ||
|                                     +----+|
+------------------------------------------+
|  [Unit Portrait] | [Commands] | [Info]   |  <- Bottom panel (40px)
+------------------------------------------+
```

### 10.2 Selection System
```lua
function handle_selection(mx, my, shift_held)
    wx, wy = screen_to_world(mx, my)

    if not shift_held then
        deselect_all()
    end

    clicked = get_entity_at(wx, wy)
    if clicked and clicked.owner == current_player then
        clicked.selected = true
        add_to_selection(clicked)
    end
end

function handle_box_select(x1, y1, x2, y2)
    deselect_all()
    for entity in entities do
        sx, sy = world_to_screen(entity.x, entity.y)
        if point_in_rect(sx, sy, x1, y1, x2, y2) then
            if entity.owner == current_player then
                entity.selected = true
            end
        end
    end
end
```

### 10.3 Command Interface
```
Right-click on ground  -> Move command
Right-click on enemy   -> Attack command
Right-click on mineral -> Gather command
Right-click on ally    -> Follow/Repair command

Hotkeys:
A - Attack move
S - Stop
H - Hold position
P - Patrol
B - Build menu
```

---

## 11. Sprite Generation System

### 11.1 Procedural Sprite Templates
```lua
function generate_sprites()
    -- Generate all game sprites programmatically

    -- Units
    generate_marine_sprite()
    generate_scv_sprite()
    generate_tank_sprite()
    -- ... etc

    -- Buildings
    generate_command_center_sprite()
    generate_barracks_sprite()
    -- ... etc

    -- Terrain
    generate_tile_sprites()
    generate_mineral_sprite()
    generate_geyser_sprite()

    -- UI elements
    generate_selection_circle()
    generate_health_bars()
end
```

### 11.2 Sprite Storage
```lua
SPRITES = {}

function create_sprite(name, width, height, draw_func)
    -- Create userdata for sprite
    local spr = userdata("u8", width, height)

    -- Draw into sprite
    set_draw_target(spr)
    draw_func()
    set_draw_target()

    SPRITES[name] = spr
end
```

---

## 12. Implementation Phases

### Phase 1: Foundation (Current)
- [x] Design document
- [ ] Core game loop
- [ ] Isometric rendering
- [ ] Basic camera controls
- [ ] Tile map rendering
- [ ] Sprite generation system

### Phase 2: Entities
- [ ] Entity base class
- [ ] Unit movement
- [ ] Building placement
- [ ] Selection system
- [ ] Basic commands (move, stop)

### Phase 3: Economy
- [ ] Resource nodes
- [ ] Worker harvesting
- [ ] Resource display
- [ ] Building construction
- [ ] Supply system

### Phase 4: Combat
- [ ] Attack system
- [ ] Damage calculation
- [ ] Unit production
- [ ] Death/destruction
- [ ] Basic AI targeting

### Phase 5: Production
- [ ] Build queues
- [ ] Tech requirements
- [ ] Research system
- [ ] All unit types
- [ ] All building types

### Phase 6: AI
- [ ] Build orders
- [ ] Army management
- [ ] Attack decisions
- [ ] Multiple difficulties

### Phase 7: Polish
- [ ] Fog of war
- [ ] Sound effects
- [ ] Minimap
- [ ] Victory/defeat
- [ ] Save/load

---

## 13. Data Tables (Quick Reference)

### Unit Stats Summary
| Unit | HP | Dmg | Range | Speed | Cost | Supply |
|------|-----|-----|-------|-------|------|--------|
| SCV | 60 | 5 | 1 | 2.5 | 50/0 | 1 |
| Marine | 40 | 6 | 4 | 2.5 | 50/0 | 1 |
| Firebat | 50 | 16 | 1 | 2.0 | 50/25 | 1 |
| Medic | 60 | 0 | 2 | 2.5 | 50/25 | 1 |
| Vulture | 80 | 20 | 5 | 4.0 | 75/0 | 2 |
| Tank | 150 | 30 | 7 | 1.5 | 150/100 | 2 |
| Goliath | 125 | 12 | 5 | 2.0 | 100/50 | 2 |
| Wraith | 120 | 8 | 5 | 5.0 | 150/100 | 2 |
| Battlecruiser | 500 | 25 | 6 | 1.5 | 400/300 | 6 |

### Building Stats Summary
| Building | HP | Cost | Time | Supply |
|----------|-----|------|------|--------|
| Command Center | 1500 | 400/0 | 100s | +10 |
| Supply Depot | 500 | 100/0 | 30s | +8 |
| Refinery | 500 | 100/0 | 40s | - |
| Barracks | 1000 | 150/0 | 60s | - |
| Factory | 1250 | 200/100 | 80s | - |
| Starport | 1300 | 150/100 | 70s | - |
| Academy | 600 | 150/0 | 50s | - |
| Armory | 750 | 100/50 | 40s | - |
| Bunker | 350 | 100/0 | 30s | - |
| Missile Turret | 200 | 75/0 | 25s | - |

---

## 14. File Structure
```
stellarcraft.p64/
    main.lua           -- Entry point, game loop
    /gfx/
        0.gfx          -- Sprite sheet
    /map/
        0.map          -- Default map data
    /sfx/
        0.sfx          -- Sound effects
```

All code consolidated in main.lua for Picotron's single-file preference.
