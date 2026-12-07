-- (Edvard / Malkkav 12-07) FlareUI Shield became the Absorb Texture default. A saved FlareUI Striped becomes Shield
-- once, only on Absorb Texture options; Striped picked for any other bar stays.
local _, ns = dofile("tools/tests/fixtures/core.lua")()

local profile = {
    unitframes = {
        units = {
            player = { absorbTexture = "FlareUI Striped", texture = "FlareUI Striped" },
            target = { absorbTexture = "FlareUI Flat" },
        },
        party = { classic = { absorbTexture = "FlareUI Striped" }, raid = { absorbTexture = "FlareUI Striped" } },
        styleProfiles = { forever = { units = { pet = { absorbTexture = "FlareUI Striped" } } } },
    },
    resourcebars = { health = { absorbTexture = "FlareUI Striped", castTexture = "FlareUI Striped" } },
    xpbar = { texture = "FlareUI Striped" },
}
local db = { global = {}, sv = { profiles = { Default = profile }, global = { shared = { absorbTexture = "FlareUI Striped" } } } }

ns.MigrateShieldAbsorb(db)
local uf = profile.unitframes
assert(uf.units.player.absorbTexture == "FlareUI Shield", "player absorb converted")
assert(uf.party.classic.absorbTexture == "FlareUI Shield" and uf.party.raid.absorbTexture == "FlareUI Shield", "party styles")
assert(uf.styleProfiles.forever.units.pet.absorbTexture == "FlareUI Shield", "a stored style's frames")
assert(profile.resourcebars.health.absorbTexture == "FlareUI Shield", "Resource Bars")
assert(db.sv.global.shared.absorbTexture == "FlareUI Shield", "account-wide store")
assert(uf.units.target.absorbTexture == "FlareUI Flat", "another absorb texture stays")
assert(uf.units.player.texture == "FlareUI Striped" and profile.resourcebars.health.castTexture == "FlareUI Striped"
    and profile.xpbar.texture == "FlareUI Striped", "Striped on other bars stays")
assert(db.global.shieldAbsorb == true)

-- once: a Striped picked again afterwards stays
uf.units.player.absorbTexture = "FlareUI Striped"
ns.MigrateShieldAbsorb(db)
assert(uf.units.player.absorbTexture == "FlareUI Striped", "runs only once")

-- nothing saved yet (a new install): only the flag
local fresh = { global = {}, sv = {} }
ns.MigrateShieldAbsorb(fresh)
assert(fresh.global.shieldAbsorb == true)

print("PASS: saved FlareUI Striped absorb textures become FlareUI Shield once, other bars untouched")
