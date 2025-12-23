--[[
    STELLARCRAFT - Picotron RTS
    A StarCraft-inspired isometric real-time strategy game
]]--

-- ============================================
-- CONSTANTS
-- ============================================
SCREEN_W = 480
SCREEN_H = 270
TILE_W = 32
TILE_H = 16
MAP_W = 64
MAP_H = 64

-- Game States
STATE_MENU = 0
STATE_LOADING = 1
STATE_PLAYING = 2
STATE_PAUSED = 3
STATE_VICTORY = 4
STATE_DEFEAT = 5

-- Tile Types
TILE_GROUND = 0
TILE_WATER = 1
TILE_CLIFF = 2
TILE_RAMP = 3
TILE_MINERALS = 4
TILE_GEYSER = 5
TILE_UNBUILDABLE = 7

-- Entity Types
ENT_UNIT = 0
ENT_BUILDING = 1
ENT_RESOURCE = 2

-- Unit States
USTATE_IDLE = 0
USTATE_MOVING = 1
USTATE_ATTACKING = 2
USTATE_GATHERING = 3
USTATE_RETURNING = 4
USTATE_BUILDING = 5
USTATE_DEAD = 6

-- ============================================
-- PARTICLE SYSTEM
-- ============================================
do
    local ParticleGroup = {}

    function create_particle_group(max_particles)
        return ParticleGroup:new(max_particles)
    end

    function ParticleGroup:new(max_particles)
        local pg = {}
        for k,v in pairs(ParticleGroup) do pg[k]=v end

        pg.max_particles = max_particles
        pg.next_to_set = 0

        -- Draw args for batch pset (x, y, color)
        pg.draw_args = userdata("f64", 3, max_particles)

        -- State tracking
        pg.pos = userdata("f64", 2, max_particles)
        pg.vel = userdata("f64", 2, max_particles)
        pg.acc = userdata("f64", 2, max_particles)
        pg.drag = userdata("f64", 2, max_particles)
        pg.life_rem = userdata("i32", 1, max_particles)
        return pg
    end

    function ParticleGroup:add_particle(colour, pos, vel, acc, drag, max_frames)
        local idx = self.next_to_set
        self.next_to_set = (self.next_to_set + 1) % self.max_particles

        self.draw_args:set(2, idx, colour)
        self.pos:set(0, idx, pos:get(0, 2))
        self.vel:set(0, idx, vel:get(0, 2))
        self.acc:set(0, idx, acc:get(0, 2))
        self.drag:set(0, idx, 1 - drag, 1 - drag)
        self.life_rem:set(0, idx, max_frames)
    end

    function ParticleGroup:update()
        self.life_rem:sub(1, true)
        self.life_rem:max(0, true)
        local msk = (1 / (self.life_rem + 1)):convert("f64")
        self.pos:max(msk * 10000, true, 0, 0, 1, 1, 2, self.max_particles)

        self.pos:add(self.vel, true)
        self.vel:mul(self.drag, true)
        self.vel:add(self.acc, true)

        self.pos:blit(self.draw_args, 0, 0, 0, 0, 2, self.max_particles)
    end

    function ParticleGroup:draw()
        pset(self.draw_args)
    end
end

-- Particle effect groups (initialized in _init)
Particles = {
    explosions = nil,
    gunfire = nil,
    flames = nil,
    smoke = nil,
    sparks = nil
}

-- Spawn explosion particles at screen position
function spawn_explosion(sx, sy, size)
    size = size or 1
    local count = flr(15 * size)
    for i = 1, count do
        local a = rnd(1)
        local speed = (1 + rnd(2)) * size
        local col = ({8, 9, 10, 10})[ceil(rnd(4))]  -- red, orange, yellow
        Particles.explosions:add_particle(
            col,
            vec(sx + rnd(4) - 2, sy + rnd(4) - 2),
            vec(sin(a) * speed, cos(a) * speed - 1),
            vec(0, 0.05),
            0.03,
            20 + rnd(30)
        )
    end
    -- Add smoke
    for i = 1, flr(8 * size) do
        local a = rnd(1)
        local col = ({5, 6, 22})[ceil(rnd(3))]  -- grays
        Particles.smoke:add_particle(
            col,
            vec(sx + rnd(6) - 3, sy + rnd(6) - 3),
            vec(sin(a) * 0.5, -0.5 - rnd(0.5)),
            vec(0, -0.01),
            0.02,
            40 + rnd(40)
        )
    end
end

-- Spawn gunfire muzzle flash at screen position toward target
function spawn_gunfire(sx, sy, tx, ty)
    local dx, dy = tx - sx, ty - sy
    local dist = sqrt(dx * dx + dy * dy)
    if dist < 1 then dist = 1 end
    dx, dy = dx / dist, dy / dist

    for i = 1, 3 do
        local spread = 0.2
        local col = ({10, 10, 9})[ceil(rnd(3))]  -- yellow/orange
        Particles.gunfire:add_particle(
            col,
            vec(sx, sy),
            vec(dx * 3 + rnd(spread) - spread/2, dy * 3 + rnd(spread) - spread/2),
            vec(0, 0),
            0.1,
            5 + rnd(5)
        )
    end
end

-- Spawn flamethrower particles
function spawn_flames(sx, sy, tx, ty)
    local dx, dy = tx - sx, ty - sy
    local dist = sqrt(dx * dx + dy * dy)
    if dist < 1 then dist = 1 end
    dx, dy = dx / dist, dy / dist

    for i = 1, 4 do
        local spread = 0.4
        local col = ({8, 9, 10, 9})[ceil(rnd(4))]
        Particles.flames:add_particle(
            col,
            vec(sx + rnd(2) - 1, sy + rnd(2) - 1),
            vec(dx * 2 + rnd(spread) - spread/2, dy * 2 + rnd(spread) - spread/2),
            vec(0, -0.02),
            0.04,
            15 + rnd(15)
        )
    end
end

-- Spawn sparks (for construction, mining, etc)
function spawn_sparks(sx, sy)
    for i = 1, 2 do
        local a = rnd(1)
        local col = ({10, 9, 7})[ceil(rnd(3))]  -- yellow, orange, white
        Particles.sparks:add_particle(
            col,
            vec(sx, sy),
            vec(sin(a) * 1.5, -1 - rnd(1)),
            vec(0, 0.1),
            0.02,
            10 + rnd(15)
        )
    end
end

-- Spawn death explosion for unit
function spawn_unit_death(sx, sy)
    spawn_explosion(sx, sy, 0.8)
end

-- Spawn building fire (for damaged buildings)
function spawn_building_fire(sx, sy)
    local col = ({8, 9, 10})[ceil(rnd(3))]
    Particles.flames:add_particle(
        col,
        vec(sx + rnd(8) - 4, sy + rnd(4) - 2),
        vec(rnd(0.2) - 0.1, -0.3 - rnd(0.3)),
        vec(0, -0.01),
        0.03,
        20 + rnd(20)
    )
    -- Occasional smoke
    if rnd(1) < 0.3 then
        local scol = ({5, 6, 22})[ceil(rnd(3))]
        Particles.smoke:add_particle(
            scol,
            vec(sx + rnd(6) - 3, sy - 4),
            vec(rnd(0.2) - 0.1, -0.4 - rnd(0.2)),
            vec(0, -0.005),
            0.01,
            50 + rnd(30)
        )
    end
end

-- Update all particle groups
function update_particles()
    if Particles.explosions then Particles.explosions:update() end
    if Particles.gunfire then Particles.gunfire:update() end
    if Particles.flames then Particles.flames:update() end
    if Particles.smoke then Particles.smoke:update() end
    if Particles.sparks then Particles.sparks:update() end
end

-- Draw all particle groups
function draw_particles()
    if Particles.smoke then Particles.smoke:draw() end
    if Particles.flames then Particles.flames:draw() end
    if Particles.explosions then Particles.explosions:draw() end
    if Particles.gunfire then Particles.gunfire:draw() end
    if Particles.sparks then Particles.sparks:draw() end
end

-- ============================================
-- SPRITE STORAGE
-- ============================================
SPRITES = {}

-- ============================================
-- DATA TABLES
-- ============================================

UNIT_DATA = {
    scv = {
        name = "SCV",
        hp = 60,
        damage = 5,
        range = 1,
        speed = 2.5,
        cost_min = 50,
        cost_gas = 0,
        supply = 1,
        build_time = 20,
        sight = 7,
        can_gather = true,
        can_build = true
    },
    marine = {
        name = "Marine",
        hp = 40,
        damage = 6,
        range = 4,
        speed = 2.5,
        cost_min = 50,
        cost_gas = 0,
        supply = 1,
        build_time = 24,
        sight = 7
    },
    firebat = {
        name = "Firebat",
        hp = 50,
        damage = 16,
        range = 1,
        speed = 2.0,
        cost_min = 50,
        cost_gas = 25,
        supply = 1,
        build_time = 24,
        sight = 7,
        requires = {"academy"}
    },
    vulture = {
        name = "Vulture",
        hp = 80,
        damage = 20,
        range = 5,
        speed = 4.0,
        cost_min = 75,
        cost_gas = 0,
        supply = 2,
        build_time = 30,
        sight = 8
    },
    tank = {
        name = "Siege Tank",
        hp = 150,
        damage = 30,
        range = 7,
        speed = 1.5,
        cost_min = 150,
        cost_gas = 100,
        supply = 2,
        build_time = 50,
        sight = 10,
        requires = {"machine_shop"}
    },
    goliath = {
        name = "Goliath",
        hp = 125,
        damage = 12,
        range = 5,
        speed = 2.0,
        cost_min = 100,
        cost_gas = 50,
        supply = 2,
        build_time = 40,
        sight = 8,
        requires = {"armory"}
    },
    wraith = {
        name = "Wraith",
        hp = 120,
        damage = 8,
        range = 5,
        speed = 5.0,
        cost_min = 150,
        cost_gas = 100,
        supply = 2,
        build_time = 60,
        sight = 7,
        is_air = true
    },
    battlecruiser = {
        name = "Battlecruiser",
        hp = 500,
        damage = 25,
        range = 6,
        speed = 1.5,
        cost_min = 400,
        cost_gas = 300,
        supply = 6,
        build_time = 133,
        sight = 11,
        is_air = true,
        requires = {"physics_lab"}
    }
}

BUILDING_DATA = {
    command_center = {
        name = "Command Center",
        hp = 1500,
        cost_min = 400,
        cost_gas = 0,
        build_time = 100,
        supply_add = 10,
        footprint = {w=2, h=2},
        produces = {"scv"},
        is_base = true
    },
    supply_depot = {
        name = "Supply Depot",
        hp = 500,
        cost_min = 100,
        cost_gas = 0,
        build_time = 30,
        supply_add = 8,
        footprint = {w=2, h=2}
    },
    refinery = {
        name = "Refinery",
        hp = 500,
        cost_min = 100,
        cost_gas = 0,
        build_time = 40,
        footprint = {w=3, h=2},
        on_geyser = true
    },
    barracks = {
        name = "Barracks",
        hp = 1000,
        cost_min = 150,
        cost_gas = 0,
        build_time = 60,
        footprint = {w=3, h=2},
        produces = {"marine", "firebat", "medic"}
    },
    factory = {
        name = "Factory",
        hp = 1250,
        cost_min = 200,
        cost_gas = 100,
        build_time = 80,
        footprint = {w=3, h=2},
        produces = {"vulture", "tank", "goliath"},
        requires = {"barracks"},
        can_addon = true
    },
    starport = {
        name = "Starport",
        hp = 1300,
        cost_min = 150,
        cost_gas = 100,
        build_time = 70,
        footprint = {w=3, h=2},
        produces = {"wraith", "battlecruiser"},
        requires = {"factory"},
        can_addon = true
    },
    academy = {
        name = "Academy",
        hp = 600,
        cost_min = 150,
        cost_gas = 0,
        build_time = 50,
        footprint = {w=3, h=2},
        requires = {"barracks"}
    },
    engineering_bay = {
        name = "Engineering Bay",
        hp = 850,
        cost_min = 125,
        cost_gas = 0,
        build_time = 35,
        footprint = {w=3, h=2}
    },
    armory = {
        name = "Armory",
        hp = 750,
        cost_min = 100,
        cost_gas = 50,
        build_time = 40,
        footprint = {w=3, h=2},
        requires = {"factory"}
    },
    bunker = {
        name = "Bunker",
        hp = 350,
        cost_min = 100,
        cost_gas = 0,
        build_time = 30,
        footprint = {w=2, h=2}
    },
    missile_turret = {
        name = "Missile Turret",
        hp = 200,
        cost_min = 75,
        cost_gas = 0,
        build_time = 25,
        footprint = {w=2, h=2},
        damage = 20,
        range = 7,
        requires = {"engineering_bay"}
    },
    science_facility = {
        name = "Science Facility",
        hp = 850,
        cost_min = 100,
        cost_gas = 150,
        build_time = 60,
        footprint = {w=3, h=2},
        requires = {"starport"},
        can_addon = true
    },
    machine_shop = {
        name = "Machine Shop",
        hp = 750,
        cost_min = 50,
        cost_gas = 50,
        build_time = 40,
        footprint = {w=2, h=2},
        is_addon = true,
        addon_for = "factory"
    },
    control_tower = {
        name = "Control Tower",
        hp = 500,
        cost_min = 50,
        cost_gas = 50,
        build_time = 40,
        footprint = {w=2, h=2},
        is_addon = true,
        addon_for = "starport"
    },
    physics_lab = {
        name = "Physics Lab",
        hp = 600,
        cost_min = 50,
        cost_gas = 50,
        build_time = 40,
        footprint = {w=2, h=2},
        is_addon = true,
        addon_for = "science_facility"
    }
}

-- ============================================
-- GLOBAL GAME STATE
-- ============================================
Game = {
    state = STATE_MENU,
    tick = 0,
    dt = 1/60,

    -- Camera
    cam_x = 0,
    cam_y = 0,
    cam_speed = 4,

    -- Selection
    selection = {},
    select_box = nil,

    -- Mouse state
    mx = 0,
    my = 0,
    mb = 0,
    mb_prev = 0,

    -- Current player
    current_player = 0,

    -- Building placement mode
    build_mode = false,
    build_type = nil,
    build_ghost_x = 0,
    build_ghost_y = 0
}

-- Buildings that SCVs can construct
SCV_BUILDABLE = {
    "supply_depot",
    "refinery",
    "barracks",
    "engineering_bay",
    "bunker",
    "missile_turret",
    "factory",
    "starport",
    "academy",
    "armory",
    "science_facility"
}

-- ============================================
-- PLAYER DATA
-- ============================================
Players = {}

function create_player(id, is_ai)
    return {
        id = id,
        is_ai = is_ai or false,

        -- Resources
        minerals = 50,
        gas = 0,
        supply = 0,
        supply_max = 0,

        -- Upgrades
        infantry_weapon = 0,
        infantry_armor = 0,
        vehicle_weapon = 0,
        vehicle_armor = 0,

        -- Owned entities
        entities = {},
        buildings = {},

        -- Tech flags
        has = {},

        -- AI state
        ai_state = "early_game",
        ai_build_index = 1
    }
end

-- ============================================
-- MAP SYSTEM
-- ============================================
Map = {
    width = MAP_W,
    height = MAP_H,
    tiles = {},
    elevation = {},
    fog = {},
    explored = {},
    spawn_points = {},
    resources = {}
}

function init_map()
    -- Initialize empty map
    for y = 0, Map.height - 1 do
        Map.tiles[y] = {}
        Map.elevation[y] = {}
        for x = 0, Map.width - 1 do
            Map.tiles[y][x] = TILE_GROUND
            Map.elevation[y][x] = 0
        end
    end

    -- Initialize fog for each player
    for pid = 0, 1 do
        Map.fog[pid] = {}
        Map.explored[pid] = {}
        for y = 0, Map.height - 1 do
            Map.fog[pid][y] = {}
            Map.explored[pid][y] = {}
            for x = 0, Map.width - 1 do
                Map.fog[pid][y][x] = "fog"
                Map.explored[pid][y][x] = false
            end
        end
    end
end

function generate_map()
    init_map()

    -- Add some terrain features
    -- Water in middle
    for y = 28, 35 do
        for x = 20, 44 do
            if (x + y) % 7 < 3 then
                Map.tiles[y][x] = TILE_WATER
            end
        end
    end

    -- Cliffs
    for i = 0, 10 do
        local cx = 15 + i
        local cy = 15
        if Map.tiles[cy] and Map.tiles[cy][cx] then
            Map.tiles[cy][cx] = TILE_CLIFF
            Map.elevation[cy][cx] = 1
        end
    end

    for i = 0, 10 do
        local cx = 38 + i
        local cy = 48
        if Map.tiles[cy] and Map.tiles[cy][cx] then
            Map.tiles[cy][cx] = TILE_CLIFF
            Map.elevation[cy][cx] = 1
        end
    end

    -- Spawn points
    Map.spawn_points = {
        {x = 8, y = 8, player = 0},
        {x = 56, y = 56, player = 1}
    }

    -- Resource nodes near spawns
    -- Player 0 resources
    Map.resources = {
        -- Player 0 base minerals
        {type = "minerals", x = 4, y = 6, amount = 1500},
        {type = "minerals", x = 5, y = 5, amount = 1500},
        {type = "minerals", x = 6, y = 4, amount = 1500},
        {type = "minerals", x = 7, y = 3, amount = 1500},
        {type = "minerals", x = 8, y = 2, amount = 1500},
        {type = "minerals", x = 9, y = 3, amount = 1500},
        {type = "minerals", x = 10, y = 4, amount = 1500},
        {type = "gas", x = 12, y = 10, amount = 5000},

        -- Player 1 base minerals
        {type = "minerals", x = 54, y = 60, amount = 1500},
        {type = "minerals", x = 55, y = 59, amount = 1500},
        {type = "minerals", x = 56, y = 58, amount = 1500},
        {type = "minerals", x = 57, y = 57, amount = 1500},
        {type = "minerals", x = 58, y = 56, amount = 1500},
        {type = "minerals", x = 59, y = 57, amount = 1500},
        {type = "minerals", x = 60, y = 58, amount = 1500},
        {type = "gas", x = 52, y = 52, amount = 5000},

        -- Expansion minerals (center-ish)
        {type = "minerals", x = 28, y = 20, amount = 1500},
        {type = "minerals", x = 29, y = 19, amount = 1500},
        {type = "minerals", x = 30, y = 18, amount = 1500},
        {type = "gas", x = 32, y = 22, amount = 5000},

        {type = "minerals", x = 34, y = 44, amount = 1500},
        {type = "minerals", x = 35, y = 43, amount = 1500},
        {type = "minerals", x = 36, y = 42, amount = 1500},
        {type = "gas", x = 32, y = 46, amount = 5000}
    }

    -- Mark resource tiles
    for _, res in ipairs(Map.resources) do
        if res.type == "minerals" then
            Map.tiles[res.y][res.x] = TILE_MINERALS
        else
            Map.tiles[res.y][res.x] = TILE_GEYSER
        end
    end
end

-- ============================================
-- COORDINATE CONVERSION
-- ============================================
function world_to_screen(wx, wy)
    local sx = (wx - wy) * (TILE_W / 2) - Game.cam_x + SCREEN_W / 2
    local sy = (wx + wy) * (TILE_H / 2) - Game.cam_y + 60
    return sx, sy
end

function screen_to_world(sx, sy)
    local ax = sx + Game.cam_x - SCREEN_W / 2
    local ay = sy + Game.cam_y - 60

    local wx = (ax / (TILE_W / 2) + ay / (TILE_H / 2)) / 2
    local wy = (ay / (TILE_H / 2) - ax / (TILE_W / 2)) / 2

    return flr(wx), flr(wy)
end

-- ============================================
-- ENTITY SYSTEM
-- ============================================
Entities = {}
EntityID = 0

function create_entity(etype, subtype, owner, x, y)
    EntityID = EntityID + 1

    local ent = {
        id = EntityID,
        etype = etype,
        subtype = subtype,
        owner = owner,

        x = x,
        y = y,
        target_x = nil,
        target_y = nil,

        state = USTATE_IDLE,
        hp = 100,
        hp_max = 100,

        frame = 0,
        direction = 0,
        selected = false,

        -- Movement
        path = nil,
        path_index = 1,
        move_progress = 0,

        -- Combat
        attack_cooldown = 0,
        attack_target = nil,

        -- Worker specific
        carrying = 0,
        carry_type = nil,

        -- Building specific
        build_progress = 0,
        build_queue = {},
        rally_x = nil,
        rally_y = nil,

        -- Production
        training_progress = 0,
        training_unit = nil
    }

    -- Apply stats from data tables
    if etype == ENT_UNIT then
        local data = UNIT_DATA[subtype]
        if data then
            ent.hp = data.hp
            ent.hp_max = data.hp
            ent.damage = data.damage or 0
            ent.range = data.range or 1
            ent.speed = data.speed or 2
            ent.sight = data.sight or 7
            ent.can_gather = data.can_gather
            ent.can_build = data.can_build
            ent.is_air = data.is_air
        end
    elseif etype == ENT_BUILDING then
        local data = BUILDING_DATA[subtype]
        if data then
            ent.hp = data.hp
            ent.hp_max = data.hp
            ent.footprint = data.footprint
            ent.produces = data.produces
            ent.is_base = data.is_base
            ent.supply_add = data.supply_add or 0
            ent.damage = data.damage
            ent.range = data.range

            -- Add to player's buildings
            if Players[owner] then
                add(Players[owner].buildings, ent)
                Players[owner].supply_max = Players[owner].supply_max + ent.supply_add
            end
        end
    elseif etype == ENT_RESOURCE then
        -- Resource node
        ent.hp = 9999
        ent.hp_max = 9999
        ent.resource_amount = 1500
        ent.resource_type = subtype
    end

    -- Track in player's entities
    if Players[owner] and etype == ENT_UNIT then
        add(Players[owner].entities, ent)
        local data = UNIT_DATA[subtype]
        if data then
            Players[owner].supply = Players[owner].supply + (data.supply or 1)
        end
    end

    add(Entities, ent)
    return ent
end

function remove_entity(ent)
    -- Remove from player lists
    if Players[ent.owner] then
        del(Players[ent.owner].entities, ent)
        del(Players[ent.owner].buildings, ent)
    end

    -- Remove from selection
    del(Game.selection, ent)

    -- Remove from main list
    del(Entities, ent)
end

-- ============================================
-- PICOTRON PALETTE (indexed 0-31)
-- ============================================
-- 0  #000000 black
-- 1  #1d2b53 dark blue
-- 2  #7e2553 dark purple
-- 3  #008751 dark green
-- 4  #ab5236 brown
-- 5  #5f574f dark gray
-- 6  #c2c3c7 light gray
-- 7  #fff1e8 white
-- 8  #ff004d red
-- 9  #ffa300 orange
-- 10 #ffec27 yellow
-- 11 #00e436 green
-- 12 #29adff blue
-- 13 #83769c lavender
-- 14 #ff77a8 pink
-- 15 #ffccaa peach
-- 16 #1c5eac medium blue
-- 17 #00a5a1 teal
-- 18 #754e97 purple
-- 19 #125359 dark teal
-- 20 #742f29 dark brown
-- 21 #492d38 dark maroon
-- 22 #a28879 tan
-- 23 #ffacc5 light pink
-- 24 #c3004c dark red
-- 25 #eb6b00 dark orange
-- 26 #90ec42 lime green
-- 27 #00b251 medium green
-- 28 #64dff6 cyan
-- 29 #bd9adf light purple
-- 30 #e40dab magenta
-- 31 #ff856d salmon

-- ============================================
-- SPRITE GENERATION
-- ============================================
function generate_sprites()
    -- Generate all game sprites programmatically

    -- Ground tiles with proper grass colors
    create_grass_tile_sprite()
    create_water_tile_sprite()
    create_cliff_tile_sprite()
    create_minerals_tile_sprite()
    create_geyser_tile_sprite()

    -- Selection circle
    create_selection_sprite()

    -- Units with proper colors
    create_scv_sprite()
    create_marine_sprite()
    create_firebat_sprite()
    create_vulture_sprite()
    create_tank_sprite()

    -- Buildings with proper colors
    create_building_sprite("command_center", 2, 2, 6, 5, 22)  -- gray metal (2x2 footprint)
    create_building_sprite("supply_depot", 2, 2, 6, 5, 22)
    create_building_sprite("barracks", 3, 2, 4, 20, 22)       -- brown
    create_building_sprite("factory", 3, 2, 5, 1, 6)          -- dark gray
    create_building_sprite("starport", 3, 2, 16, 1, 12)       -- blue

    -- UI elements
    create_healthbar_sprites()
end

function create_grass_tile_sprite()
    local spr = userdata("u8", TILE_W, TILE_H)
    set_draw_target(spr)
    cls(0)

    local hw = TILE_W / 2
    local hh = TILE_H / 2

    -- Fill diamond with grass - base color dark green (3)
    for y = 0, TILE_H - 1 do
        local dy = abs(y - hh + 0.5)
        local width = flr((1 - dy / hh) * hw)
        for x = hw - width, hw + width - 1 do
            if x >= 0 and x < TILE_W then
                -- Vary grass color for texture
                local noise = (x * 7 + y * 13) % 5
                local col = 3  -- dark green base
                if noise == 0 then
                    col = 27  -- medium green highlight
                elseif noise == 1 then
                    col = 19  -- dark teal shadow
                end
                pset(x, y, col)
            end
        end
    end

    -- Highlight edge (top-left lit)
    line(hw, 0, TILE_W - 2, hh - 1, 27)   -- medium green
    line(0, hh, hw - 1, 0, 27)

    -- Shadow edge (bottom-right dark)
    line(TILE_W - 1, hh, hw, TILE_H - 1, 19)  -- dark teal
    line(hw, TILE_H - 1, 1, hh, 19)

    set_draw_target()
    SPRITES["tile_ground"] = spr
end

function create_water_tile_sprite()
    local spr = userdata("u8", TILE_W, TILE_H)
    set_draw_target(spr)
    cls(0)

    local hw = TILE_W / 2
    local hh = TILE_H / 2

    -- Fill diamond with water - dark blue base
    for y = 0, TILE_H - 1 do
        local dy = abs(y - hh + 0.5)
        local width = flr((1 - dy / hh) * hw)
        for x = hw - width, hw + width - 1 do
            if x >= 0 and x < TILE_W then
                local wave = (x + y * 2) % 6
                local col = 1   -- dark blue base
                if wave < 2 then
                    col = 16  -- medium blue
                elseif wave == 2 then
                    col = 12  -- light blue highlight
                end
                pset(x, y, col)
            end
        end
    end

    -- Water shine
    line(hw, 1, TILE_W - 3, hh - 1, 28)  -- cyan highlight
    line(1, hh, hw - 1, 1, 28)

    -- Dark edge
    line(TILE_W - 1, hh, hw, TILE_H - 1, 1)
    line(hw, TILE_H - 1, 0, hh, 1)

    set_draw_target()
    SPRITES["tile_water"] = spr
end

function create_cliff_tile_sprite()
    local spr = userdata("u8", TILE_W, TILE_H)
    set_draw_target(spr)
    cls(0)

    local hw = TILE_W / 2
    local hh = TILE_H / 2

    -- Fill diamond with rock/cliff colors
    for y = 0, TILE_H - 1 do
        local dy = abs(y - hh + 0.5)
        local width = flr((1 - dy / hh) * hw)
        for x = hw - width, hw + width - 1 do
            if x >= 0 and x < TILE_W then
                local noise = (x * 3 + y * 7) % 4
                local col = 5   -- dark gray base
                if noise == 0 then
                    col = 6   -- light gray highlight
                elseif noise == 1 then
                    col = 22  -- tan
                end
                pset(x, y, col)
            end
        end
    end

    -- Highlight
    line(hw, 0, TILE_W - 2, hh - 1, 6)
    line(0, hh, hw - 1, 0, 6)

    -- Shadow
    line(TILE_W - 1, hh, hw, TILE_H - 1, 21)  -- dark maroon
    line(hw, TILE_H - 1, 1, hh, 21)

    set_draw_target()
    SPRITES["tile_cliff"] = spr
end

function create_minerals_tile_sprite()
    local spr = userdata("u8", TILE_W, TILE_H)
    set_draw_target(spr)
    cls(0)

    local hw = TILE_W / 2
    local hh = TILE_H / 2

    -- Ground base first (dark green)
    for y = 0, TILE_H - 1 do
        local dy = abs(y - hh + 0.5)
        local width = flr((1 - dy / hh) * hw)
        for x = hw - width, hw + width - 1 do
            if x >= 0 and x < TILE_W then
                pset(x, y, 19)  -- dark teal ground
            end
        end
    end

    -- Blue crystal formation in center
    -- Main crystal body
    rectfill(hw - 4, hh - 3, hw + 4, hh + 2, 12)   -- blue
    rectfill(hw - 3, hh - 4, hw + 3, hh + 3, 16)   -- medium blue

    -- Crystal highlights
    pset(hw - 2, hh - 3, 28)   -- cyan sparkle
    pset(hw + 1, hh - 2, 28)
    pset(hw, hh - 4, 7)        -- white sparkle
    line(hw - 3, hh - 2, hw - 1, hh - 4, 28)

    -- Crystal shadows
    pset(hw + 2, hh + 1, 1)    -- dark blue shadow
    pset(hw + 3, hh, 1)

    set_draw_target()
    SPRITES["tile_minerals"] = spr
end

function create_geyser_tile_sprite()
    local spr = userdata("u8", TILE_W, TILE_H)
    set_draw_target(spr)
    cls(0)

    local hw = TILE_W / 2
    local hh = TILE_H / 2

    -- Ground base (darker)
    for y = 0, TILE_H - 1 do
        local dy = abs(y - hh + 0.5)
        local width = flr((1 - dy / hh) * hw)
        for x = hw - width, hw + width - 1 do
            if x >= 0 and x < TILE_W then
                pset(x, y, 5)  -- dark gray rock
            end
        end
    end

    -- Geyser vent (green gas)
    circfill(hw, hh, 5, 19)      -- dark teal pit
    circfill(hw, hh, 3, 3)       -- dark green
    circfill(hw, hh - 1, 2, 11)  -- bright green gas

    -- Gas wisps/highlights
    pset(hw - 1, hh - 3, 26)     -- lime green
    pset(hw + 1, hh - 2, 26)
    pset(hw, hh - 4, 11)         -- green sparkle
    line(hw, hh - 2, hw + 2, hh - 4, 26)

    set_draw_target()
    SPRITES["tile_geyser"] = spr
end

function create_scv_sprite()
    local spr = userdata("u8", 16, 16)
    set_draw_target(spr)
    cls(0)

    -- SCV - yellow/orange worker mech
    -- Body
    circfill(8, 10, 5, 9)    -- orange body
    circfill(8, 10, 4, 10)   -- yellow highlight

    -- Cockpit/head
    circfill(8, 6, 3, 6)     -- light gray
    circfill(8, 5, 2, 7)     -- white highlight

    -- Arms/tools
    line(3, 8, 5, 10, 5)     -- dark gray arm
    line(11, 8, 13, 10, 5)
    pset(3, 8, 10)           -- yellow tool tip
    pset(13, 8, 10)

    -- Outline
    circ(8, 10, 5, 25)       -- dark orange outline

    set_draw_target()
    SPRITES["unit_scv"] = spr
end

function create_marine_sprite()
    local spr = userdata("u8", 16, 16)
    set_draw_target(spr)
    cls(0)

    -- Marine - blue armor
    -- Body armor
    circfill(8, 10, 5, 16)   -- medium blue body
    circfill(8, 9, 4, 12)    -- light blue highlight

    -- Helmet
    circfill(8, 5, 3, 16)    -- medium blue
    circfill(8, 4, 2, 12)    -- light blue top

    -- Visor
    rectfill(6, 5, 10, 6, 28) -- cyan visor

    -- Gun
    rectfill(11, 7, 14, 9, 5)  -- dark gray gun
    pset(14, 8, 10)            -- muzzle flash

    -- Outline
    circ(8, 10, 5, 1)        -- dark blue outline

    set_draw_target()
    SPRITES["unit_marine"] = spr
end

function create_firebat_sprite()
    local spr = userdata("u8", 16, 16)
    set_draw_target(spr)
    cls(0)

    -- Firebat - red/orange flame trooper
    -- Bulky body
    circfill(8, 10, 6, 8)    -- red body
    circfill(8, 9, 5, 9)     -- orange highlight

    -- Helmet with mask
    circfill(8, 5, 3, 8)     -- red
    rectfill(5, 5, 11, 7, 5) -- dark gray mask
    pset(7, 6, 10)           -- eye glow
    pset(9, 6, 10)

    -- Flamethrowers
    rectfill(1, 8, 4, 10, 5)   -- left arm
    rectfill(12, 8, 15, 10, 5) -- right arm
    pset(1, 9, 10)             -- flame tip
    pset(15, 9, 10)

    -- Outline
    circ(8, 10, 6, 24)       -- dark red outline

    set_draw_target()
    SPRITES["unit_firebat"] = spr
end

function create_vulture_sprite()
    local spr = userdata("u8", 16, 16)
    set_draw_target(spr)
    cls(0)

    -- Vulture - hover bike, teal/gray
    -- Main body (elongated)
    rectfill(3, 8, 13, 12, 5)   -- dark gray body
    rectfill(4, 7, 12, 11, 6)   -- light gray top

    -- Cockpit
    rectfill(6, 6, 10, 8, 17)   -- teal cockpit
    pset(8, 6, 28)              -- cyan windshield

    -- Hover glow
    line(4, 13, 12, 13, 28)     -- cyan hover effect
    pset(5, 14, 12)
    pset(11, 14, 12)

    -- Front
    pset(13, 9, 10)             -- yellow headlight
    pset(14, 10, 10)

    set_draw_target()
    SPRITES["unit_vulture"] = spr
end

function create_tank_sprite()
    local spr = userdata("u8", 20, 16)
    set_draw_target(spr)
    cls(0)

    -- Siege Tank - large, gray/brown
    -- Treads
    rectfill(2, 11, 18, 15, 5)   -- dark gray treads
    rectfill(3, 12, 17, 14, 21)  -- dark detail

    -- Hull
    rectfill(4, 7, 16, 12, 6)    -- light gray hull
    rectfill(5, 6, 15, 11, 22)   -- tan top

    -- Turret
    circfill(10, 8, 4, 5)        -- dark gray turret
    circfill(10, 7, 3, 6)        -- lighter top

    -- Cannon
    rectfill(12, 6, 19, 8, 5)    -- cannon barrel
    pset(19, 7, 0)               -- bore

    set_draw_target()
    SPRITES["unit_tank"] = spr
end

function create_selection_sprite()
    local spr = userdata("u8", TILE_W, TILE_H)
    set_draw_target(spr)
    cls(0)

    local hw = TILE_W / 2
    local hh = TILE_H / 2

    -- Green selection diamond outline
    line(hw, 1, TILE_W - 2, hh, 11)
    line(TILE_W - 2, hh, hw, TILE_H - 2, 11)
    line(hw, TILE_H - 2, 1, hh, 11)
    line(1, hh, hw, 1, 11)

    set_draw_target()
    SPRITES["selection"] = spr
end

function create_unit_sprite(name, color)
    local spr = userdata("u8", 16, 16)
    set_draw_target(spr)
    cls(0)

    -- Simple unit shape - oval body
    circfill(8, 10, 5, color)
    circfill(8, 6, 3, color + 1)  -- Head/top

    -- Outline
    circ(8, 10, 5, color - 1)

    set_draw_target()
    SPRITES["unit_" .. name] = spr
end

function create_building_sprite(name, w, h, color_top, color_shadow, color_highlight)
    local pw = w * TILE_W
    local ph = h * TILE_H + 20  -- Extra height for building

    local spr = userdata("u8", pw, ph)
    set_draw_target(spr)
    cls(0)

    -- Draw isometric building
    local hw = pw / 2
    local hh = h * TILE_H / 2
    local height = 16

    -- Left face (shadow side)
    for y = hh + height, hh + height + h * TILE_H / 2 do
        local ratio = (y - hh - height) / (h * TILE_H / 2)
        local x1 = 4 - ratio * 4
        local x2 = hw - ratio * (hw - 4)
        line(x1, y, x2, y + (h * TILE_H / 2), color_shadow)
    end

    -- Right face (lit side)
    for y = hh + height, hh + height + h * TILE_H / 2 do
        local ratio = (y - hh - height) / (h * TILE_H / 2)
        local x1 = pw - 4 + ratio * 4
        local x2 = hw + ratio * (hw - 4)
        line(x1, y, x2, y + (h * TILE_H / 2), color_top)
    end

    -- Top face fill
    for y = 0, h * TILE_H do
        local dy = abs(y - hh)
        local wdth = flr((1 - dy / hh) * (hw - 4))
        for x = hw - wdth, hw + wdth do
            if x >= 0 and x < pw then
                pset(x, y + height, color_top)
            end
        end
    end

    -- Top edge highlight
    line(hw, height, pw - 6, hh + height - 2, color_highlight)
    line(4, hh + height - 2, hw, height, color_highlight)

    -- Window/detail with proper color
    rectfill(hw - 6, height + 4, hw + 6, height + hh - 2, color_shadow)
    rectfill(hw - 4, height + 6, hw + 4, height + hh - 4, 28)  -- cyan window

    -- Door
    rectfill(hw - 3, height + hh + 2, hw + 3, height + hh + 8, color_shadow)

    set_draw_target()
    SPRITES["building_" .. name] = spr
end

function create_healthbar_sprites()
    -- Green health bar
    local hp = userdata("u8", 32, 4)
    set_draw_target(hp)
    cls(0)
    rectfill(0, 0, 31, 3, 11)  -- Green
    rect(0, 0, 31, 3, 0)
    set_draw_target()
    SPRITES["healthbar_green"] = hp

    -- Red health bar
    local hpr = userdata("u8", 32, 4)
    set_draw_target(hpr)
    cls(0)
    rectfill(0, 0, 31, 3, 8)  -- Red
    rect(0, 0, 31, 3, 0)
    set_draw_target()
    SPRITES["healthbar_red"] = hpr

    -- Background
    local hpbg = userdata("u8", 32, 4)
    set_draw_target(hpbg)
    cls(0)
    rectfill(0, 0, 31, 3, 1)  -- Dark
    rect(0, 0, 31, 3, 0)
    set_draw_target()
    SPRITES["healthbar_bg"] = hpbg
end

-- ============================================
-- RENDERING
-- ============================================
function draw_map()
    -- Screen is 480x270 pixels
    -- Tiles are 32x16 pixels (isometric diamond)
    -- Due to isometric projection, we need to calculate coverage carefully
    --
    -- For a 480x270 screen:
    -- Horizontal: need ~480/16 = 30 tiles in each diagonal direction
    -- Vertical: need ~270/8 = 34 tiles in each diagonal direction
    -- Add extra margin for camera movement and tile overlap

    -- Calculate visible tile range from all 4 corners of screen
    local tl_wx, tl_wy = screen_to_world(0, 0)
    local tr_wx, tr_wy = screen_to_world(SCREEN_W, 0)
    local bl_wx, bl_wy = screen_to_world(0, SCREEN_H)
    local br_wx, br_wy = screen_to_world(SCREEN_W, SCREEN_H)

    -- Find bounds - need min/max across all corners
    local min_wx = min(min(tl_wx, tr_wx), min(bl_wx, br_wx))
    local max_wx = max(max(tl_wx, tr_wx), max(bl_wx, br_wx))
    local min_wy = min(min(tl_wy, tr_wy), min(bl_wy, br_wy))
    local max_wy = max(max(tl_wy, tr_wy), max(bl_wy, br_wy))

    -- Add generous margin for tile overlap and rounding
    local margin = 4
    local start_wx = max(0, min_wx - margin)
    local start_wy = max(0, min_wy - margin)
    local end_wx = min(Map.width - 1, max_wx + margin)
    local end_wy = min(Map.height - 1, max_wy + margin)

    -- Draw tiles in isometric order (back to front)
    for wy = start_wy, end_wy do
        for wx = start_wx, end_wx do
            local sx, sy = world_to_screen(wx, wy)

            -- Skip if completely off screen (with margin for tile size)
            if sx > -TILE_W and sx < SCREEN_W + TILE_W and
               sy > -TILE_H and sy < SCREEN_H + TILE_H then

                local tile = Map.tiles[wy] and Map.tiles[wy][wx] or TILE_GROUND
                local sprite_name = "tile_ground"

                if tile == TILE_WATER then
                    sprite_name = "tile_water"
                elseif tile == TILE_CLIFF then
                    sprite_name = "tile_cliff"
                elseif tile == TILE_MINERALS then
                    sprite_name = "tile_minerals"
                elseif tile == TILE_GEYSER then
                    sprite_name = "tile_geyser"
                end

                local spr = SPRITES[sprite_name]
                if spr then
                    spr_draw(spr, sx - TILE_W/2, sy)
                end
            end
        end
    end
end

function draw_entities()
    -- Sort entities by depth (y + x)
    local sorted = {}
    for _, ent in ipairs(Entities) do
        add(sorted, ent)
    end

    -- Simple bubble sort by depth
    for i = 1, #sorted - 1 do
        for j = 1, #sorted - i do
            local a = sorted[j]
            local b = sorted[j + 1]
            if (a.y + a.x) > (b.y + b.x) then
                sorted[j] = b
                sorted[j + 1] = a
            end
        end
    end

    -- Draw entities
    for _, ent in ipairs(sorted) do
        draw_entity(ent)
    end
end

-- Draw a dithered oval shadow
function draw_shadow(sx, sy, rx, ry)
    -- Draw dithered ellipse shadow using fill pattern
    -- rx = horizontal radius, ry = vertical radius
    fillp(0x5A5A)  -- 50% dither pattern (checkerboard)
    for y = -ry, ry do
        local ratio = 1 - (y * y) / (ry * ry)
        if ratio > 0 then
            local half_w = flr(rx * sqrt(ratio))
            rectfill(sx - half_w, sy + y, sx + half_w, sy + y, 0x10)  -- dark with transparency
        end
    end
    fillp()  -- Reset fill pattern
end

function draw_entity(ent)
    local sx, sy = world_to_screen(ent.x, ent.y)

    -- Skip if off screen
    if sx < -64 or sx > SCREEN_W + 64 or sy < -64 or sy > SCREEN_H + 64 then
        return
    end

    -- Draw shadow first (under everything)
    if ent.etype == ENT_UNIT then
        draw_shadow(sx, sy + 2, 6, 3)
    end

    -- Draw selection circle
    if ent.selected then
        local sel = SPRITES["selection"]
        if sel then
            spr_draw(sel, sx - TILE_W/2, sy)
        end
    end

    -- Draw sprite based on type
    if ent.etype == ENT_UNIT then
        local spr = SPRITES["unit_" .. ent.subtype]
        if spr then
            spr_draw(spr, sx - 8, sy - 12)
        else
            -- Fallback circle
            local col = (ent.owner == 0) and 12 or 8
            circfill(sx, sy - 4, 4, col)
        end
    elseif ent.etype == ENT_BUILDING then
        local spr = SPRITES["building_" .. ent.subtype]
        if spr then
            local fp = ent.footprint or {w=2, h=2}
            spr_draw(spr, sx - (fp.w * TILE_W) / 2, sy - 16)
        else
            -- Fallback rectangle
            local col = (ent.owner == 0) and 12 or 8
            local fp = ent.footprint or {w=2, h=2}
            rectfill(sx - fp.w * 8, sy - 16, sx + fp.w * 8, sy + fp.h * 4, col)
        end
    end

    -- Draw health bar for damaged entities
    if ent.hp < ent.hp_max then
        draw_health_bar(sx, sy - 20, ent.hp, ent.hp_max, ent.owner)
    end
end

function draw_health_bar(x, y, hp, hp_max, owner)
    local w = 24
    local hp_ratio = hp / hp_max
    local hp_w = flr(w * hp_ratio)

    -- Background
    rectfill(x - w/2, y, x + w/2, y + 3, 1)

    -- Health
    local col = (owner == Game.current_player) and 11 or 8
    if hp_ratio < 0.3 then col = 8 end
    rectfill(x - w/2, y, x - w/2 + hp_w, y + 3, col)

    -- Border
    rect(x - w/2, y, x + w/2, y + 3, 0)
end

function spr_draw(spr, x, y)
    -- Draw userdata sprite at position
    if spr then
        sspr(spr, 0, 0, spr:width(), spr:height(), x, y)
    end
end

-- ============================================
-- UI RENDERING
-- ============================================
function draw_ui()
    -- Top bar - resources
    rectfill(0, 0, SCREEN_W, 14, 1)

    local p = Players[Game.current_player]
    if p then
        print("Minerals: " .. p.minerals, 8, 4, 12)
        print("Gas: " .. p.gas, 120, 4, 11)
        print("Supply: " .. p.supply .. "/" .. p.supply_max, 200, 4, 7)
    end

    -- Bottom panel
    rectfill(0, SCREEN_H - 40, SCREEN_W, SCREEN_H, 1)
    line(0, SCREEN_H - 40, SCREEN_W, SCREEN_H - 40, 6)

    -- Selection info
    if #Game.selection > 0 then
        local ent = Game.selection[1]
        print(ent.subtype, 8, SCREEN_H - 35, 7)
        print("HP: " .. ent.hp .. "/" .. ent.hp_max, 8, SCREEN_H - 25, 7)

        if #Game.selection > 1 then
            print("(" .. #Game.selection .. " selected)", 8, SCREEN_H - 15, 6)
            -- Clear button lists when multiple selected
            Game.build_buttons = nil
            Game.production_buttons = nil
        else
            -- Show production options for single selected building
            if ent.etype == ENT_BUILDING then
                Game.build_buttons = nil  -- Clear SCV build buttons
                draw_production_ui(ent)
            elseif ent.etype == ENT_UNIT and ent.can_build then
                Game.production_buttons = nil  -- Clear production buttons
                -- Show build menu for SCVs
                draw_scv_build_ui(ent)
            else
                -- Neither building nor builder - clear both
                Game.build_buttons = nil
                Game.production_buttons = nil
            end
        end
    else
        -- Nothing selected - clear button lists
        Game.build_buttons = nil
        Game.production_buttons = nil
    end

    -- Minimap
    draw_minimap()

    -- Building placement ghost
    if Game.build_mode and Game.build_type then
        draw_build_ghost()
    end

    -- Selection box
    if Game.select_box then
        local sb = Game.select_box
        rect(sb.x1, sb.y1, sb.x2, sb.y2, 11)
    end
end

function draw_build_ghost()
    -- Get mouse position in world coords
    local wx, wy = screen_to_world(Game.mx, Game.my)
    wx = flr(wx)
    wy = flr(wy)

    -- Store ghost position
    Game.build_ghost_x = wx
    Game.build_ghost_y = wy

    local bdata = BUILDING_DATA[Game.build_type]
    if not bdata then return end

    local fp = bdata.footprint or {w=2, h=2}

    -- Check if placement is valid
    local valid = can_place_building(wx, wy, Game.build_type, Game.current_player)

    -- Draw ghost footprint
    for dy = 0, fp.h - 1 do
        for dx = 0, fp.w - 1 do
            local sx, sy = world_to_screen(wx + dx, wy + dy)
            local col = valid and 11 or 8  -- Green if valid, red if not

            -- Draw diamond outline for each tile
            local hw = TILE_W / 2
            local hh = TILE_H / 2
            line(sx, sy + hh, sx + hw, sy, col)
            line(sx + hw, sy, sx, sy - hh + TILE_H, col)
            line(sx, sy - hh + TILE_H, sx - hw, sy, col)
            line(sx - hw, sy, sx, sy + hh, col)
        end
    end

    -- Draw building name
    local sx, sy = world_to_screen(wx, wy)
    print(bdata.name, sx - 20, sy - 24, valid and 11 or 8)
    print("Cost: " .. bdata.cost_min .. "m", sx - 20, sy - 16, 7)

    -- Instructions
    print("Left click to place, Right click to cancel", 10, 20, 7)
end

function can_place_building(wx, wy, build_type, owner)
    local bdata = BUILDING_DATA[build_type]
    if not bdata then return false end

    local fp = bdata.footprint or {w=2, h=2}

    -- Check map bounds
    if wx < 0 or wy < 0 or wx + fp.w > Map.width or wy + fp.h > Map.height then
        return false
    end

    -- Check each tile in footprint
    for dy = 0, fp.h - 1 do
        for dx = 0, fp.w - 1 do
            local tx = wx + dx
            local ty = wy + dy

            -- Check tile type (must be ground)
            local tile = Map.tiles[ty] and Map.tiles[ty][tx]
            if tile ~= TILE_GROUND then
                -- Exception: refinery must be on geyser
                if build_type == "refinery" and tile == TILE_GEYSER then
                    -- OK
                else
                    return false
                end
            end

            -- Check for existing buildings/units
            for _, ent in ipairs(Entities) do
                if ent.etype == ENT_BUILDING then
                    local efp = ent.footprint or {w=2, h=2}
                    if tx >= flr(ent.x) and tx < flr(ent.x) + efp.w and
                       ty >= flr(ent.y) and ty < flr(ent.y) + efp.h then
                        return false
                    end
                end
            end
        end
    end

    -- Check resources
    local p = Players[owner]
    if not p then return false end
    if p.minerals < bdata.cost_min then return false end
    if p.gas < (bdata.cost_gas or 0) then return false end

    return true
end

function start_building_construction(scv, build_type, wx, wy)
    local bdata = BUILDING_DATA[build_type]
    if not bdata then return false end

    local p = Players[scv.owner]
    if not p then return false end

    -- Deduct resources
    p.minerals = p.minerals - bdata.cost_min
    p.gas = p.gas - (bdata.cost_gas or 0)

    -- Create building (starts at partial HP, SCV will "build" it)
    local building = create_entity(ENT_BUILDING, build_type, scv.owner, wx, wy)
    building.hp = flr(bdata.hp * 0.1)  -- Start at 10% HP
    building.build_progress = 0
    building.under_construction = true

    -- Mark player as having this building type
    p.has[build_type] = true

    -- Send SCV to build
    scv.state = USTATE_BUILDING
    scv.build_target = building
    scv.target_x = wx
    scv.target_y = wy

    return true
end

function draw_scv_build_ui(scv)
    -- Store button positions for click detection
    Game.build_buttons = {}

    local btn_x = 120
    local btn_y = SCREEN_H - 36
    local btn_w = 28
    local btn_h = 12
    local btn_spacing = 2

    -- Show first 6 buildable structures
    local shown = 0
    for i, btype in ipairs(SCV_BUILDABLE) do
        if shown >= 6 then break end
        local bdata = BUILDING_DATA[btype]
        if bdata then
            -- Check requirements
            local can_build = true
            if bdata.requires then
                for _, req in ipairs(bdata.requires) do
                    if not Players[scv.owner].has[req] then
                        can_build = false
                        break
                    end
                end
            end

            if can_build then
                shown = shown + 1
                local x = btn_x + ((shown - 1) % 3) * (btn_w + btn_spacing)
                local y = btn_y + flr((shown - 1) / 3) * (btn_h + btn_spacing)

                -- Button background
                local col = 5  -- dark gray
                local p = Players[scv.owner]
                local can_afford = p and p.minerals >= bdata.cost_min and p.gas >= (bdata.cost_gas or 0)

                if can_afford then
                    col = 3  -- dark green - can build
                else
                    col = 2  -- dark purple - can't afford
                end

                rectfill(x, y, x + btn_w, y + btn_h, col)
                rect(x, y, x + btn_w, y + btn_h, 6)

                -- Building name (abbreviated)
                local name = btype:sub(1, 3):upper()
                print(name, x + 2, y + 3, 7)

                -- Store button for click detection
                add(Game.build_buttons, {
                    x1 = x, y1 = y,
                    x2 = x + btn_w, y2 = y + btn_h,
                    build_type = btype,
                    scv = scv
                })
            end
        end
    end

    -- Label
    print("BUILD:", 120, SCREEN_H - 46, 7)
end

function draw_production_ui(building)
    local data = BUILDING_DATA[building.subtype]
    if not data or not data.produces then return end

    -- Store button positions for click detection
    Game.production_buttons = {}

    local btn_x = 120
    local btn_y = SCREEN_H - 36
    local btn_w = 28
    local btn_h = 12
    local btn_spacing = 2

    -- Draw production buttons
    for i, unit_type in ipairs(data.produces) do
        local unit_data = UNIT_DATA[unit_type]
        if unit_data then
            local x = btn_x + (i - 1) * (btn_w + btn_spacing)
            local y = btn_y

            -- Button background
            local col = 5  -- dark gray
            local p = Players[building.owner]
            local can_afford = p and p.minerals >= unit_data.cost_min and p.gas >= (unit_data.cost_gas or 0)
            local has_supply = p and p.supply + (unit_data.supply or 1) <= p.supply_max

            if can_afford and has_supply then
                col = 3  -- dark green - can build
            else
                col = 2  -- dark purple - can't afford
            end

            rectfill(x, y, x + btn_w, y + btn_h, col)
            rect(x, y, x + btn_w, y + btn_h, 6)

            -- Unit name (abbreviated)
            local name = unit_type:sub(1, 3):upper()
            print(name, x + 2, y + 3, 7)

            -- Store button for click detection
            add(Game.production_buttons, {
                x1 = x, y1 = y,
                x2 = x + btn_w, y2 = y + btn_h,
                unit_type = unit_type,
                building = building
            })
        end
    end

    -- Show current production progress
    if building.training_unit then
        local unit_data = UNIT_DATA[building.training_unit]
        if unit_data then
            local progress = building.training_progress / unit_data.build_time
            local bar_w = 80
            local bar_x = btn_x
            local bar_y = SCREEN_H - 10

            -- Progress bar background
            rectfill(bar_x, bar_y, bar_x + bar_w, bar_y + 6, 5)
            -- Progress bar fill
            rectfill(bar_x, bar_y, bar_x + bar_w * progress, bar_y + 6, 11)
            rect(bar_x, bar_y, bar_x + bar_w, bar_y + 6, 6)

            print("Building: " .. building.training_unit, btn_x, SCREEN_H - 20, 7)
        end
    end

    -- Show queue
    if building.build_queue and #building.build_queue > 0 then
        print("Queue: " .. #building.build_queue, btn_x + 90, SCREEN_H - 20, 6)
    end
end

-- Helper: Convert world coords to minimap isometric coords
function world_to_minimap(wx, wy, mm_cx, mm_cy, mm_w, mm_h)
    -- The isometric map diamond has these world corners:
    -- Top: (0, 0), Right: (Map.width, 0), Bottom: (Map.width, Map.height), Left: (0, Map.height)
    -- We need to map this to minimap diamond centered at (mm_cx, mm_cy)

    -- Normalize to 0-1 range based on map size
    local norm_x = wx / Map.width
    local norm_y = wy / Map.height

    -- Isometric projection: x maps to horizontal, y maps to vertical offset
    -- The diamond shape means: top is (0.5, 0), right is (1, 0.5), bottom is (0.5, 1), left is (0, 0.5)
    local iso_x = (norm_x - norm_y) * 0.5 + 0.5  -- 0 to 1, with 0.5 being center
    local iso_y = (norm_x + norm_y) * 0.5        -- 0 to 1, with 0.5 being center

    -- Map to minimap pixel coords
    local mx = mm_cx + (iso_x - 0.5) * mm_w
    local my = mm_cy + (iso_y - 0.5) * mm_h

    return mx, my
end

-- Helper: Convert minimap coords back to world coords
function minimap_to_world(mx, my, mm_cx, mm_cy, mm_w, mm_h)
    -- Reverse the process
    local iso_x = (mx - mm_cx) / mm_w + 0.5
    local iso_y = (my - mm_cy) / mm_h + 0.5

    -- Reverse isometric projection
    local norm_x = iso_x + iso_y - 0.5
    local norm_y = iso_y - iso_x + 0.5

    -- Scale back to world coords
    local wx = norm_x * Map.width
    local wy = norm_y * Map.height

    return wx, wy
end

-- Helper: Check if point is inside minimap diamond
function point_in_minimap_diamond(px, py, mm_cx, mm_cy, mm_w, mm_h)
    -- Transform point relative to center
    local rx = abs(px - mm_cx)
    local ry = abs(py - mm_cy)
    -- Diamond check: |x|/hw + |y|/hh <= 1
    return (rx / (mm_w / 2) + ry / (mm_h / 2)) <= 1
end

function draw_minimap()
    -- Minimap dimensions and position (diamond shape)
    local mm_w = 80   -- total width of diamond
    local mm_h = 40   -- total height of diamond
    local mm_cx = SCREEN_W - 50  -- center x
    local mm_cy = SCREEN_H - 20  -- center y (moved up slightly)

    -- Store minimap params globally for click detection
    Game.minimap = {
        cx = mm_cx,
        cy = mm_cy,
        w = mm_w,
        h = mm_h
    }

    -- Draw diamond background (filled)
    -- Top point, right point, bottom point, left point
    local top_x, top_y = mm_cx, mm_cy - mm_h / 2
    local right_x, right_y = mm_cx + mm_w / 2, mm_cy
    local bottom_x, bottom_y = mm_cx, mm_cy + mm_h / 2
    local left_x, left_y = mm_cx - mm_w / 2, mm_cy

    -- Fill diamond with dark green background
    for y = top_y, bottom_y do
        local progress = 0
        if y <= mm_cy then
            progress = (y - top_y) / (mm_cy - top_y)
        else
            progress = 1 - (y - mm_cy) / (bottom_y - mm_cy)
        end
        local half_w = (mm_w / 2) * progress
        if half_w > 0 then
            line(mm_cx - half_w, y, mm_cx + half_w, y, 3)
        end
    end

    -- Draw terrain on minimap using isometric projection
    for wy = 0, Map.height - 1 do
        for wx = 0, Map.width - 1 do
            local tile = Map.tiles[wy] and Map.tiles[wy][wx] or TILE_GROUND
            local col = nil

            if tile == TILE_WATER then
                col = 1   -- dark blue
            elseif tile == TILE_CLIFF then
                col = 5   -- dark gray
            elseif tile == TILE_MINERALS then
                col = 12  -- blue crystal
            elseif tile == TILE_GEYSER then
                col = 11  -- green gas
            end

            if col then
                local px, py = world_to_minimap(wx, wy, mm_cx, mm_cy, mm_w, mm_h)
                pset(px, py, col)
            end
        end
    end

    -- Draw entities as dots (units and buildings)
    for _, ent in ipairs(Entities) do
        local px, py = world_to_minimap(ent.x, ent.y, mm_cx, mm_cy, mm_w, mm_h)

        local col = 7
        if ent.owner == 0 then
            col = 11  -- Green for player
        elseif ent.owner == 1 then
            col = 8   -- Red for enemy
        end

        if ent.etype == ENT_RESOURCE then
            col = (ent.subtype == "minerals") and 12 or 26
        end

        -- Draw buildings as small rectangles
        if ent.etype == ENT_BUILDING then
            rectfill(px - 1, py - 1, px + 1, py + 1, col)
        else
            -- Units as 2-pixel dots
            pset(px, py, col)
            if ent.etype == ENT_UNIT then
                pset(px + 1, py, col)
            end
        end
    end

    -- Draw camera view indicator
    -- Get the 4 corners of the screen in world coords
    local corners = {}
    corners[1] = {screen_to_world(0, 0)}
    corners[2] = {screen_to_world(SCREEN_W, 0)}
    corners[3] = {screen_to_world(SCREEN_W, SCREEN_H)}
    corners[4] = {screen_to_world(0, SCREEN_H)}

    -- Convert corners to minimap coords and draw view rectangle
    local mm_corners = {}
    for i = 1, 4 do
        local mx, my = world_to_minimap(corners[i][1], corners[i][2], mm_cx, mm_cy, mm_w, mm_h)
        mm_corners[i] = {x = mx, y = my}
    end

    -- Draw view outline as diamond/parallelogram
    line(mm_corners[1].x, mm_corners[1].y, mm_corners[2].x, mm_corners[2].y, 7)
    line(mm_corners[2].x, mm_corners[2].y, mm_corners[3].x, mm_corners[3].y, 7)
    line(mm_corners[3].x, mm_corners[3].y, mm_corners[4].x, mm_corners[4].y, 7)
    line(mm_corners[4].x, mm_corners[4].y, mm_corners[1].x, mm_corners[1].y, 7)

    -- Draw diamond border
    line(top_x, top_y, right_x, right_y, 6)
    line(right_x, right_y, bottom_x, bottom_y, 6)
    line(bottom_x, bottom_y, left_x, left_y, 6)
    line(left_x, left_y, top_x, top_y, 6)
end

-- ============================================
-- INPUT HANDLING
-- ============================================
function handle_input()
    -- Update mouse state
    Game.mb_prev = Game.mb
    Game.mx, Game.my, Game.mb = mouse()

    -- Camera scrolling with arrow keys
    if btn(0) then Game.cam_x = Game.cam_x - Game.cam_speed end  -- Left
    if btn(1) then Game.cam_x = Game.cam_x + Game.cam_speed end  -- Right
    if btn(2) then Game.cam_y = Game.cam_y - Game.cam_speed end  -- Up
    if btn(3) then Game.cam_y = Game.cam_y + Game.cam_speed end  -- Down

    -- Camera scrolling with WASD
    if key("a") then Game.cam_x = Game.cam_x - Game.cam_speed end
    if key("d") then Game.cam_x = Game.cam_x + Game.cam_speed end
    if key("w") then Game.cam_y = Game.cam_y - Game.cam_speed end
    if key("s") then Game.cam_y = Game.cam_y + Game.cam_speed end

    -- Edge scrolling with mouse (5px edge, exclude UI areas)
    -- Minimap area: roughly SCREEN_W-90 to SCREEN_W, SCREEN_H-50 to SCREEN_H
    local in_minimap_area = Game.mx > SCREEN_W - 95 and Game.my > SCREEN_H - 55
    local in_bottom_panel = Game.my > SCREEN_H - 40

    -- Left edge (not in bottom panel)
    if Game.mx < 5 and not in_bottom_panel then
        Game.cam_x = Game.cam_x - Game.cam_speed
    end
    -- Right edge (not in minimap area)
    if Game.mx > SCREEN_W - 5 and not in_minimap_area then
        Game.cam_x = Game.cam_x + Game.cam_speed
    end
    -- Top edge (not in top bar - top bar is solid, but allow edge scroll above it conceptually)
    if Game.my < 5 then
        Game.cam_y = Game.cam_y - Game.cam_speed
    end
    -- Bottom edge (not in minimap area or bottom panel buttons)
    if Game.my > SCREEN_H - 5 and not in_minimap_area then
        Game.cam_y = Game.cam_y + Game.cam_speed
    end

    -- Clamp camera - allow full map exploration
    -- Camera represents center of view in isometric space
    -- Map goes from 0,0 to MAP_W,MAP_H in world coords
    -- Need to convert to screen-space bounds
    local max_cam_x = (Map.width + Map.height) * (TILE_W / 2) - SCREEN_W / 2
    local max_cam_y = (Map.width + Map.height) * (TILE_H / 2) - SCREEN_H / 2
    Game.cam_x = mid(-SCREEN_W / 2, Game.cam_x, max_cam_x)
    Game.cam_y = mid(-50, Game.cam_y, max_cam_y)

    -- Mouse clicks
    local click = (Game.mb > 0 and Game.mb_prev == 0)
    local release = (Game.mb == 0 and Game.mb_prev > 0)

    -- Check for minimap click first (highest priority)
    if click and Game.minimap then
        local mm = Game.minimap
        if point_in_minimap_diamond(Game.mx, Game.my, mm.cx, mm.cy, mm.w, mm.h) then
            -- Convert minimap click to world coords and center camera there
            local wx, wy = minimap_to_world(Game.mx, Game.my, mm.cx, mm.cy, mm.w, mm.h)
            -- Convert world coords to camera position
            Game.cam_x = (wx - wy) * (TILE_W / 2)
            Game.cam_y = (wx + wy) * (TILE_H / 2) - 60
            return  -- Don't process other clicks
        end
    end

    -- Right click - commands or cancel build mode
    if click and Game.mb == 2 then
        if Game.build_mode then
            -- Cancel build mode
            Game.build_mode = false
            Game.build_type = nil
        else
            handle_right_click()
        end
    end

    -- Left click handling - track for click vs drag detection
    if click and Game.mb == 1 then
        -- Store click start position for drag detection
        Game.click_start_x = Game.mx
        Game.click_start_y = Game.my
        Game.is_dragging = false
    end

    -- Check if we're dragging (mouse moved more than 4 pixels from click start)
    if Game.mb == 1 and Game.click_start_x then
        local drag_dist = abs(Game.mx - Game.click_start_x) + abs(Game.my - Game.click_start_y)
        if drag_dist > 4 then
            Game.is_dragging = true
        end
    end

    -- Box selection - only start if dragging
    if Game.mb == 1 and Game.is_dragging and Game.my > 14 and Game.my < SCREEN_H - 40 then
        if not Game.select_box then
            Game.select_box = {
                x1 = Game.click_start_x, y1 = Game.click_start_y,
                x2 = Game.mx, y2 = Game.my
            }
        else
            Game.select_box.x2 = Game.mx
            Game.select_box.y2 = Game.my
        end
    end

    -- On release
    if release then
        if Game.select_box and Game.is_dragging then
            -- Was dragging - do box select
            handle_box_select()
        elseif not Game.is_dragging and Game.click_start_x then
            -- Was a simple click - do single selection
            handle_left_click()
        end
        Game.select_box = nil
        Game.click_start_x = nil
        Game.click_start_y = nil
        Game.is_dragging = false
    end
end

function handle_left_click()
    -- Handle build mode placement
    if Game.build_mode and Game.build_type then
        local wx, wy = Game.build_ghost_x, Game.build_ghost_y
        if can_place_building(wx, wy, Game.build_type, Game.current_player) then
            -- Find the SCV that will build
            local builder = nil
            for _, ent in ipairs(Game.selection) do
                if ent.etype == ENT_UNIT and ent.can_build then
                    builder = ent
                    break
                end
            end

            if builder then
                start_building_construction(builder, Game.build_type, wx, wy)
                Game.build_mode = false
                Game.build_type = nil
            end
        end
        return
    end

    -- Check build buttons (SCV build menu)
    if Game.build_buttons then
        for _, btn in ipairs(Game.build_buttons) do
            if Game.mx >= btn.x1 and Game.mx <= btn.x2 and
               Game.my >= btn.y1 and Game.my <= btn.y2 then
                -- Enter build mode
                Game.build_mode = true
                Game.build_type = btn.build_type
                return
            end
        end
    end

    -- Check production buttons first (in bottom panel)
    if Game.production_buttons then
        for _, btn in ipairs(Game.production_buttons) do
            if Game.mx >= btn.x1 and Game.mx <= btn.x2 and
               Game.my >= btn.y1 and Game.my <= btn.y2 then
                -- Clicked a production button
                queue_unit_production(btn.building, btn.unit_type)
                return
            end
        end
    end

    if Game.my < 14 or Game.my > SCREEN_H - 40 then
        return  -- UI area
    end

    local wx, wy = screen_to_world(Game.mx, Game.my)

    -- Find entity at click - check buildings with footprint, then units
    local clicked = nil

    -- First check buildings (they have larger footprints)
    for _, ent in ipairs(Entities) do
        if ent.etype == ENT_BUILDING then
            local fp = ent.footprint or {w=2, h=2}
            -- Check if click is within building footprint
            if wx >= flr(ent.x) and wx < flr(ent.x) + fp.w and
               wy >= flr(ent.y) and wy < flr(ent.y) + fp.h then
                clicked = ent
                break
            end
        end
    end

    -- Then check units and resources (use screen-space distance for accuracy)
    if not clicked then
        local best_dist = 20  -- Max click distance in pixels
        for _, ent in ipairs(Entities) do
            if ent.etype ~= ENT_BUILDING then
                -- Check screen-space distance for more accurate clicking
                local ent_sx, ent_sy = world_to_screen(ent.x, ent.y)
                local screen_dx = abs(Game.mx - ent_sx)
                local screen_dy = abs(Game.my - (ent_sy - 8))  -- Offset for unit sprite center
                local screen_dist = sqrt(screen_dx * screen_dx + screen_dy * screen_dy)

                if screen_dist < best_dist then
                    best_dist = screen_dist
                    clicked = ent
                end
            end
        end
    end

    -- Clear selection
    for _, ent in ipairs(Game.selection) do
        ent.selected = false
    end
    Game.selection = {}

    -- Select clicked entity
    if clicked and clicked.owner == Game.current_player then
        clicked.selected = true
        add(Game.selection, clicked)
    end
end

function handle_right_click()
    if #Game.selection == 0 then return end

    local wx, wy = screen_to_world(Game.mx, Game.my)

    -- Clamp target to map bounds
    wx = mid(0, wx, Map.width - 1)
    wy = mid(0, wy, Map.height - 1)

    -- Check if clicking on entity
    local target = nil
    for _, ent in ipairs(Entities) do
        if flr(ent.x) == wx and flr(ent.y) == wy then
            target = ent
            break
        end
    end

    -- Calculate formation positions for group move
    local unit_count = 0
    for _, ent in ipairs(Game.selection) do
        if ent.etype == ENT_UNIT then
            unit_count = unit_count + 1
        end
    end

    -- Formation: spread units in a grid pattern around destination
    local spacing = 1.2
    local cols = ceil(sqrt(unit_count))
    local unit_index = 0

    -- Issue commands to selection
    for _, ent in ipairs(Game.selection) do
        if ent.etype == ENT_UNIT then
            if target then
                if target.etype == ENT_RESOURCE and ent.can_gather then
                    -- Gather command
                    ent.state = USTATE_GATHERING
                    ent.target_x = target.x
                    ent.target_y = target.y
                    ent.gather_target = target
                elseif target.owner ~= ent.owner then
                    -- Attack command
                    ent.state = USTATE_ATTACKING
                    ent.attack_target = target
                else
                    -- Move to friendly with formation offset
                    local row = flr(unit_index / cols)
                    local col = unit_index % cols
                    local offset_x = (col - cols / 2) * spacing
                    local offset_y = (row - cols / 2) * spacing

                    ent.state = USTATE_MOVING
                    ent.target_x = mid(0, wx + offset_x, Map.width - 1)
                    ent.target_y = mid(0, wy + offset_y, Map.height - 1)
                    unit_index = unit_index + 1
                end
            else
                -- Move command with formation offset
                local row = flr(unit_index / cols)
                local col = unit_index % cols
                local offset_x = (col - cols / 2) * spacing
                local offset_y = (row - cols / 2) * spacing

                ent.state = USTATE_MOVING
                ent.target_x = mid(0, wx + offset_x, Map.width - 1)
                ent.target_y = mid(0, wy + offset_y, Map.height - 1)
                unit_index = unit_index + 1
            end
        end
    end
end

function handle_box_select()
    local sb = Game.select_box
    local x1 = min(sb.x1, sb.x2)
    local y1 = min(sb.y1, sb.y2)
    local x2 = max(sb.x1, sb.x2)
    local y2 = max(sb.y1, sb.y2)

    -- Clear previous selection
    for _, ent in ipairs(Game.selection) do
        ent.selected = false
    end
    Game.selection = {}

    -- Select units in box
    for _, ent in ipairs(Entities) do
        if ent.owner == Game.current_player and ent.etype == ENT_UNIT then
            local sx, sy = world_to_screen(ent.x, ent.y)
            if sx >= x1 and sx <= x2 and sy >= y1 and sy <= y2 then
                ent.selected = true
                add(Game.selection, ent)
            end
        end
    end
end

-- ============================================
-- GAME LOGIC
-- ============================================
function update_entities()
    for _, ent in ipairs(Entities) do
        if ent.etype == ENT_UNIT then
            update_unit(ent)
        elseif ent.etype == ENT_BUILDING then
            update_building(ent)
        end
    end

    -- Remove dead entities with death effects
    for i = #Entities, 1, -1 do
        local ent = Entities[i]
        if ent.hp <= 0 then
            -- Spawn death explosion
            local sx, sy = world_to_screen(ent.x, ent.y)
            if ent.etype == ENT_UNIT then
                spawn_unit_death(sx, sy - 8)
            elseif ent.etype == ENT_BUILDING then
                spawn_explosion(sx, sy - 16, 1.5)
            end
            remove_entity(ent)
        end
    end

    -- Spawn fire on damaged buildings
    for _, ent in ipairs(Entities) do
        if ent.etype == ENT_BUILDING and ent.hp < ent.hp_max * 0.5 then
            if rnd(1) < 0.1 then  -- 10% chance per frame
                local sx, sy = world_to_screen(ent.x, ent.y)
                spawn_building_fire(sx, sy - 10)
            end
        end
    end
end

function update_unit(unit)
    -- Update attack cooldown
    if unit.attack_cooldown > 0 then
        unit.attack_cooldown = unit.attack_cooldown - Game.dt
    end

    if unit.state == USTATE_MOVING then
        update_unit_movement(unit)
    elseif unit.state == USTATE_ATTACKING then
        update_unit_combat(unit)
    elseif unit.state == USTATE_GATHERING then
        update_unit_gathering(unit)
    elseif unit.state == USTATE_RETURNING then
        update_unit_returning(unit)
    elseif unit.state == USTATE_BUILDING then
        update_unit_building(unit)
    elseif unit.state == USTATE_IDLE then
        -- Check for nearby enemies
        local enemy = find_nearest_enemy(unit, 6)
        if enemy then
            unit.attack_target = enemy
            unit.state = USTATE_ATTACKING
        end
    end
end

function update_unit_building(unit)
    local target = unit.build_target

    if not target or target.hp <= 0 then
        unit.build_target = nil
        unit.state = USTATE_IDLE
        return
    end

    -- Check if construction is complete
    if not target.under_construction then
        unit.build_target = nil
        unit.state = USTATE_IDLE
        return
    end

    local dx = target.x - unit.x
    local dy = target.y - unit.y
    local dist = sqrt(dx * dx + dy * dy)

    if dist > 2 then
        -- Move to building site
        unit.target_x = target.x
        unit.target_y = target.y
        update_unit_movement(unit)
        unit.state = USTATE_BUILDING  -- Keep building state
    else
        -- Construct! Increase building HP over time
        local bdata = BUILDING_DATA[target.subtype]
        if bdata then
            local build_rate = bdata.hp / bdata.build_time * Game.dt
            target.hp = min(target.hp + build_rate, bdata.hp)
            target.build_progress = target.hp / bdata.hp

            -- Spawn construction sparks occasionally
            if rnd(1) < 0.15 then
                local sx, sy = world_to_screen(target.x, target.y)
                spawn_sparks(sx + rnd(16) - 8, sy - 8 + rnd(8) - 4)
            end

            -- Construction complete?
            if target.hp >= bdata.hp then
                target.under_construction = false
                target.build_progress = 1
                unit.build_target = nil
                unit.state = USTATE_IDLE
            end
        end
    end
end

function update_unit_movement(unit)
    if not unit.target_x then
        unit.state = USTATE_IDLE
        return
    end

    local dx = unit.target_x - unit.x
    local dy = unit.target_y - unit.y
    local dist = sqrt(dx * dx + dy * dy)

    if dist < 0.5 then
        unit.x = unit.target_x
        unit.y = unit.target_y
        unit.target_x = nil
        unit.target_y = nil
        unit.state = USTATE_IDLE
        return
    end

    -- Calculate separation force from nearby units (only when multiple units moving together)
    local sep_x, sep_y = 0, 0
    local sep_radius = 1.2  -- Units try to stay this far apart
    local sep_strength = 0.3
    local nearby_moving_units = 0

    for _, other in ipairs(Entities) do
        if other ~= unit and other.etype == ENT_UNIT then
            local ox = other.x - unit.x
            local oy = other.y - unit.y
            local odist = sqrt(ox * ox + oy * oy)

            if odist < sep_radius and odist > 0.01 then
                -- Only apply separation if other unit is also moving
                if other.state == USTATE_MOVING then
                    nearby_moving_units = nearby_moving_units + 1
                    local force = (sep_radius - odist) / sep_radius
                    sep_x = sep_x - (ox / odist) * force * sep_strength
                    sep_y = sep_y - (oy / odist) * force * sep_strength
                end
            end
        end
    end

    -- Combine movement toward target with separation
    local move_x = dx / dist
    local move_y = dy / dist

    -- Only apply separation if there are nearby moving units
    if nearby_moving_units > 0 then
        move_x = move_x + sep_x
        move_y = move_y + sep_y
    end

    -- Normalize combined movement
    local move_dist = sqrt(move_x * move_x + move_y * move_y)
    if move_dist > 0.01 then
        move_x = move_x / move_dist
        move_y = move_y / move_dist
    end

    -- Move toward target
    local speed = (unit.speed or 2) * Game.dt
    unit.x = unit.x + move_x * speed
    unit.y = unit.y + move_y * speed

    -- Clamp unit position to valid map bounds
    unit.x = mid(0, unit.x, Map.width - 1)
    unit.y = mid(0, unit.y, Map.height - 1)

    -- Update direction (8 directions)
    local angle = atan2(move_y, move_x)
    unit.direction = flr((angle + 0.0625) * 8) % 8
end

function update_unit_combat(unit)
    local target = unit.attack_target

    if not target or target.hp <= 0 then
        unit.attack_target = nil
        unit.state = USTATE_IDLE
        return
    end

    local dx = target.x - unit.x
    local dy = target.y - unit.y
    local dist = sqrt(dx * dx + dy * dy)

    local range = unit.range or 1

    if dist > range then
        -- Move closer
        unit.target_x = target.x
        unit.target_y = target.y
        update_unit_movement(unit)
    elseif unit.attack_cooldown <= 0 then
        -- Attack!
        local damage = unit.damage or 5
        target.hp = target.hp - damage
        unit.attack_cooldown = 1  -- 1 second cooldown

        -- Face target
        local angle = atan2(dy, dx)
        unit.direction = flr((angle + 0.0625) * 8) % 8

        -- Spawn attack particles based on unit type
        local unit_sx, unit_sy = world_to_screen(unit.x, unit.y)
        local target_sx, target_sy = world_to_screen(target.x, target.y)

        if unit.subtype == "firebat" then
            -- Flamethrower effect
            spawn_flames(unit_sx, unit_sy - 8, target_sx, target_sy - 8)
        elseif unit.subtype == "marine" or unit.subtype == "goliath" or unit.subtype == "wraith" then
            -- Gunfire effect
            spawn_gunfire(unit_sx, unit_sy - 8, target_sx, target_sy - 8)
        elseif unit.subtype == "tank" then
            -- Tank cannon - bigger explosion at target
            spawn_gunfire(unit_sx, unit_sy - 8, target_sx, target_sy - 8)
            spawn_explosion(target_sx, target_sy - 8, 0.5)
        else
            -- Default melee spark effect (SCV, etc)
            spawn_sparks(target_sx, target_sy - 8)
        end
    end
end

function update_unit_gathering(unit)
    local target = unit.gather_target

    if not target then
        unit.state = USTATE_IDLE
        return
    end

    local dx = target.x - unit.x
    local dy = target.y - unit.y
    local dist = sqrt(dx * dx + dy * dy)

    if dist > 1 then
        -- Move to resource
        unit.target_x = target.x
        unit.target_y = target.y
        update_unit_movement(unit)
        unit.state = USTATE_GATHERING
    else
        -- At resource, gather
        if unit.carrying < 8 then
            unit.carrying = unit.carrying + 1
            unit.carry_type = target.subtype
            target.resource_amount = (target.resource_amount or 0) - 1
        end

        if unit.carrying >= 8 or (target.resource_amount or 0) <= 0 then
            -- Go return resources
            unit.state = USTATE_RETURNING

            -- Find nearest base
            local base = find_nearest_base(unit, unit.owner)
            if base then
                unit.target_x = base.x
                unit.target_y = base.y
                unit.return_target = base
            end
        end
    end
end

function update_unit_returning(unit)
    local base = unit.return_target

    if not base then
        unit.state = USTATE_IDLE
        return
    end

    local dx = base.x - unit.x
    local dy = base.y - unit.y
    local dist = sqrt(dx * dx + dy * dy)

    if dist > 2 then
        update_unit_movement(unit)
        unit.state = USTATE_RETURNING
    else
        -- Deposit resources
        local p = Players[unit.owner]
        if p then
            if unit.carry_type == "minerals" then
                p.minerals = p.minerals + unit.carrying
            else
                p.gas = p.gas + unit.carrying
            end
        end
        unit.carrying = 0

        -- Go back to gathering
        if unit.gather_target and (unit.gather_target.resource_amount or 0) > 0 then
            unit.state = USTATE_GATHERING
            unit.target_x = unit.gather_target.x
            unit.target_y = unit.gather_target.y
        else
            unit.state = USTATE_IDLE
        end
    end
end

function update_building(building)
    -- Production
    if building.training_unit then
        building.training_progress = building.training_progress + Game.dt

        local data = UNIT_DATA[building.training_unit]
        if data and building.training_progress >= data.build_time then
            -- Spawn unit
            local rx = building.rally_x or (building.x + 2)
            local ry = building.rally_y or (building.y + 2)
            local unit = create_entity(ENT_UNIT, building.training_unit, building.owner, building.x + 1, building.y + 1)
            unit.target_x = rx
            unit.target_y = ry
            unit.state = USTATE_MOVING

            building.training_unit = nil
            building.training_progress = 0

            -- Start next in queue
            if #building.build_queue > 0 then
                local next_unit = building.build_queue[1]
                del(building.build_queue, next_unit)
                start_training(building, next_unit)
            end
        end
    end
end

function start_training(building, unit_type)
    local data = UNIT_DATA[unit_type]
    local p = Players[building.owner]

    if not data or not p then return false end

    -- Check resources
    if p.minerals < data.cost_min or p.gas < (data.cost_gas or 0) then
        return false
    end

    -- Check supply
    if p.supply + (data.supply or 1) > p.supply_max then
        return false
    end

    -- Deduct cost
    p.minerals = p.minerals - data.cost_min
    p.gas = p.gas - (data.cost_gas or 0)

    building.training_unit = unit_type
    building.training_progress = 0

    return true
end

function queue_unit_production(building, unit_type)
    -- Initialize queue if needed
    if not building.build_queue then
        building.build_queue = {}
    end

    -- Check if building can produce this unit
    local bdata = BUILDING_DATA[building.subtype]
    if not bdata or not bdata.produces then return false end

    local can_produce = false
    for _, prod in ipairs(bdata.produces) do
        if prod == unit_type then
            can_produce = true
            break
        end
    end
    if not can_produce then return false end

    -- If not currently training, start immediately
    if not building.training_unit then
        return start_training(building, unit_type)
    else
        -- Add to queue (max 5 in queue)
        if #building.build_queue < 5 then
            local data = UNIT_DATA[unit_type]
            local p = Players[building.owner]

            -- Check if can afford
            if p and data then
                if p.minerals >= data.cost_min and p.gas >= (data.cost_gas or 0) then
                    if p.supply + (data.supply or 1) <= p.supply_max then
                        -- Deduct cost now
                        p.minerals = p.minerals - data.cost_min
                        p.gas = p.gas - (data.cost_gas or 0)
                        add(building.build_queue, unit_type)
                        return true
                    end
                end
            end
        end
    end

    return false
end

-- ============================================
-- UTILITY FUNCTIONS
-- ============================================
function find_nearest_enemy(unit, range)
    local nearest = nil
    local nearest_dist = range + 1

    for _, ent in ipairs(Entities) do
        if ent.owner ~= unit.owner and ent.hp > 0 then
            local dx = ent.x - unit.x
            local dy = ent.y - unit.y
            local dist = sqrt(dx * dx + dy * dy)

            if dist < nearest_dist then
                nearest = ent
                nearest_dist = dist
            end
        end
    end

    return nearest
end

function find_nearest_base(unit, owner)
    local nearest = nil
    local nearest_dist = 9999

    for _, ent in ipairs(Entities) do
        if ent.owner == owner and ent.etype == ENT_BUILDING and ent.is_base then
            local dx = ent.x - unit.x
            local dy = ent.y - unit.y
            local dist = sqrt(dx * dx + dy * dy)

            if dist < nearest_dist then
                nearest = ent
                nearest_dist = dist
            end
        end
    end

    return nearest
end

function distance(a, b)
    local dx = b.x - a.x
    local dy = b.y - a.y
    return sqrt(dx * dx + dy * dy)
end

-- ============================================
-- AI SYSTEM
-- ============================================
function update_ai(player)
    if not player.is_ai then return end

    -- Simple AI behavior
    local tick = Game.tick

    -- Send idle workers to gather (check frequently)
    if tick % 30 == 0 or tick < 5 then
        for _, ent in ipairs(player.entities) do
            -- Check if this is an idle SCV that should gather
            local is_scv = (ent.subtype == "scv")
            local is_idle = (ent.state == USTATE_IDLE)
            local not_carrying = ((ent.carrying or 0) == 0)

            if is_scv and is_idle and not_carrying then
                -- Find nearest mineral to this SCV
                local nearest = nil
                local nearest_dist = 9999
                for _, res in ipairs(Map.resources) do
                    if res.type == "minerals" then
                        local dx = res.x - ent.x
                        local dy = res.y - ent.y
                        local dist = sqrt(dx * dx + dy * dy)
                        if dist < nearest_dist then
                            nearest = res
                            nearest_dist = dist
                        end
                    end
                end

                if nearest then
                    -- Find matching resource entity
                    for _, e in ipairs(Entities) do
                        if e.etype == ENT_RESOURCE and e.x == nearest.x and e.y == nearest.y then
                            ent.gather_target = e
                            ent.target_x = e.x
                            ent.target_y = e.y
                            ent.state = USTATE_GATHERING
                            break
                        end
                    end
                end
            end
        end
    end

    -- Build workers (check every 60 ticks)
    if tick % 60 == 0 then
        local worker_count = 0
        for _, ent in ipairs(player.entities) do
            if ent.subtype == "scv" then
                worker_count = worker_count + 1
            end
        end

        -- Build more SCVs if we have less than 8 and enough minerals
        if worker_count < 8 and player.minerals >= 50 then
            for _, b in ipairs(player.buildings) do
                if b.subtype == "command_center" and not b.training_unit and not b.under_construction then
                    start_training(b, "scv")
                    break
                end
            end
        end
    end

    -- Build military (check every 90 ticks)
    if tick % 90 == 0 then
        for _, b in ipairs(player.buildings) do
            if b.subtype == "barracks" and not b.training_unit and not b.under_construction then
                if player.minerals >= 50 and player.supply < player.supply_max then
                    start_training(b, "marine")
                end
            end
        end
    end

    -- Build supply depot if needed (every 120 ticks)
    if tick % 120 == 0 then
        if player.supply >= player.supply_max - 2 and player.minerals >= 100 then
            -- Find an SCV to build supply depot
            for _, ent in ipairs(player.entities) do
                if ent.subtype == "scv" and (ent.state == USTATE_IDLE or ent.state == USTATE_GATHERING) then
                    -- Find a place to build near command center
                    local cc = nil
                    for _, b in ipairs(player.buildings) do
                        if b.subtype == "command_center" then
                            cc = b
                            break
                        end
                    end

                    if cc then
                        -- Try to find valid build location
                        for attempt = 1, 10 do
                            local bx = flr(cc.x) + rnd(8) - 4
                            local by = flr(cc.y) + rnd(8) - 4
                            if can_place_building(bx, by, "supply_depot", player.id) then
                                start_building_construction(ent, "supply_depot", bx, by)
                                break
                            end
                        end
                    end
                    break
                end
            end
        end
    end

    -- Attack with army when strong enough (every 300 ticks)
    if tick % 300 == 0 then
        local marines = {}
        for _, ent in ipairs(player.entities) do
            if ent.subtype == "marine" and ent.state == USTATE_IDLE then
                add(marines, ent)
            end
        end

        if #marines >= 4 then
            -- Find enemy base
            local target_x, target_y = 8, 8  -- Player spawn
            for _, ent in ipairs(Entities) do
                if ent.owner == 0 and ent.etype == ENT_BUILDING then
                    target_x = ent.x
                    target_y = ent.y
                    break
                end
            end

            for _, m in ipairs(marines) do
                m.target_x = target_x + rnd(4) - 2
                m.target_y = target_y + rnd(4) - 2
                m.state = USTATE_MOVING
            end
        end
    end
end

-- ============================================
-- GAME SETUP
-- ============================================
function setup_game()
    -- Create players
    Players[0] = create_player(0, false)  -- Human
    Players[1] = create_player(1, true)   -- AI

    -- Give starting resources
    Players[0].minerals = 50
    Players[1].minerals = 50

    -- Generate map
    generate_map()

    -- Create resource entities
    for _, res in ipairs(Map.resources) do
        local ent = create_entity(ENT_RESOURCE, res.type, -1, res.x, res.y)
        ent.resource_amount = res.amount
    end

    -- Create starting units for player 0
    local sp0 = Map.spawn_points[1]
    local cc0 = create_entity(ENT_BUILDING, "command_center", 0, sp0.x, sp0.y)

    for i = 1, 4 do
        local scv = create_entity(ENT_UNIT, "scv", 0, sp0.x + 3 + i, sp0.y + 2)
    end

    -- Create starting units for player 1 (AI)
    local sp1 = Map.spawn_points[2]
    local cc1 = create_entity(ENT_BUILDING, "command_center", 1, sp1.x, sp1.y)

    for i = 1, 4 do
        local scv = create_entity(ENT_UNIT, "scv", 1, sp1.x + 3 + i, sp1.y + 2)
    end

    -- Add barracks for AI
    create_entity(ENT_BUILDING, "barracks", 1, sp1.x - 4, sp1.y + 2)

    -- Center camera on player start
    Game.cam_x = sp0.x * TILE_W / 2
    Game.cam_y = sp0.y * TILE_H / 2
end

-- ============================================
-- MAIN GAME LOOP
-- ============================================
function _init()
    -- Generate sprites
    generate_sprites()

    -- Initialize particle systems
    Particles.explosions = create_particle_group(200)
    Particles.gunfire = create_particle_group(100)
    Particles.flames = create_particle_group(150)
    Particles.smoke = create_particle_group(200)
    Particles.sparks = create_particle_group(100)

    -- Setup game
    setup_game()

    Game.state = STATE_PLAYING
end

function _update()
    Game.tick = Game.tick + 1

    if Game.state == STATE_PLAYING then
        handle_input()
        update_entities()
        update_particles()

        -- Update AI (explicitly call for each player)
        if Players[0] then update_ai(Players[0]) end
        if Players[1] then update_ai(Players[1]) end
    elseif Game.state == STATE_MENU then
        -- Menu input
        if btnp(4) or btnp(5) then
            setup_game()
            Game.state = STATE_PLAYING
        end
    end
end

function _draw()
    -- Clear to dark green (matches grass shadow) so any gaps look natural
    cls(19)

    if Game.state == STATE_PLAYING then
        draw_map()
        draw_entities()
        draw_particles()
        draw_ui()
    elseif Game.state == STATE_MENU then
        draw_menu()
    elseif Game.state == STATE_VICTORY then
        cls(0)
        print("VICTORY!", SCREEN_W/2 - 30, SCREEN_H/2, 11)
        print("Press X to continue", SCREEN_W/2 - 55, SCREEN_H/2 + 20, 7)
    elseif Game.state == STATE_DEFEAT then
        cls(0)
        print("DEFEAT", SCREEN_W/2 - 25, SCREEN_H/2, 8)
        print("Press X to continue", SCREEN_W/2 - 55, SCREEN_H/2 + 20, 7)
    end

    -- Debug info (only in playing state)
    if Game.state == STATE_PLAYING then
        print("FPS: " .. stat(7), 4, SCREEN_H - 8, 6)

        -- AI debug info
        if Players[1] then
            local ai = Players[1]
            local scv_count = 0
            local idle_count = 0
            for _, e in ipairs(ai.entities) do
                if e.subtype == "scv" then
                    scv_count = scv_count + 1
                    if e.state == USTATE_IDLE then idle_count = idle_count + 1 end
                end
            end
            print("AI: " .. ai.minerals .. "m " .. scv_count .. "scv " .. idle_count .. "idle", 100, SCREEN_H - 8, 8)
        end
    end
end

function draw_menu()
    cls(1)

    print("STELLARCRAFT", SCREEN_W/2 - 50, 60, 12)
    print("A Picotron RTS", SCREEN_W/2 - 45, 80, 7)

    print("Press X or O to Start", SCREEN_W/2 - 65, 140, 11)

    print("Controls:", SCREEN_W/2 - 30, 170, 6)
    print("Arrow keys / Edge scroll - Move camera", SCREEN_W/2 - 100, 185, 7)
    print("Left click - Select units", SCREEN_W/2 - 70, 195, 7)
    print("Right click - Move/Attack", SCREEN_W/2 - 65, 205, 7)
    print("Drag - Box select", SCREEN_W/2 - 45, 215, 7)
end
