
#!/usr/bin/env bash
# In-game check for Refined Types (slice 1): FE / Soul / Source storage on a Refined
# Storage network.
#
# The game is built from **two** packages — the parent (Refined Storage) and this add-on —
# by `tools/build-game.sh`; the exports it prints are what this script reads.
#
# The End arena (stone floor at y=63, the network at y=64):
#   controller 40 - cable 41 - disk drive 42 - network energizer 43 -
#   64k energy block 44 - 64k soul block 45
# The energizer sits between the drive and the storage blocks so that breaking the storage
# blocks leaves it on the network (its component still reaches the controller through the
# drive), which is what the drain legs need.
# Every mod command is typed with `ctl chat "/cmd"` because `ctl command` runs the console
# path and bypasses the native command hook.
#
# Default run (the modded game):
#  - the three families' blocks exist and the energizer's network is online with 2 storage
#    blocks, 1 energizer, 1 controller and 1 drive; `energy 0/64000`, `soul 0/65536`
#    (the jar's tiers), `usage 8 FE/t` (2 for the 64k energy block + 6 for the 64k soul one);
#  - with nothing in the energy storage the energizer runs on its 1000 FE buffer and goes
#    inactive when that is gone (`energizer 0/1000 inactive`, block state `active=false`);
#  - `/refinedtypes insert ... energy 5000` fills the 64k block (`energy 5000/64000`), the
#    energizer is active again, and the storage drains by the usage over the next ticks;
#  - breaking the soul block drops the usage to 2 FE/t: the usage is the nodes';
#  - with no energy storage at all a deposit is refused (the network took 0);
#  - a refinedtypes disk right-clicked onto the parent's drive goes into it and leaves the
#    hand, and is then the network's only energy storage: a deposit lands in it
#    (`energy 4000/64000`) and the energizer drains it (the amount is written back into the
#    disk's item component each tick);
#  - a broken controller takes the network offline (totals 0, deposits refused), and the
#    disk still holds what it held when the controller comes back.
#
# Slice 3 (0.1.3): a broken storage block's own item carries the amount it held. A 256k
# block on its own network (controller + cable, no energizer, so nothing draws) takes 5,000,
# is broken with a pickaxe, the drop's `data get entity @s SelectedItem` carries
# `minecraft:block_entity_data` with `Amount:5000`, and placing that item back reads
# `energy 5000/256000` again. The differentials: a freshly given block places `0/256000`, and
# a payload doctored to 999,999,999 places `256000/256000` (clamped).
#
# Slice 4 (0.1.4): the Network Energizer's menu — the mod's only menu. A 256k network takes
# 5,000, the energizer is used, and the port's menu opens with the readout in its eight data
# slots (the stored amount and the capacity, four 16-bit limbs each). `/refinedtypes menu`
# reads them back, a screenshot measures the 16×70 bar, and a network with nothing but the
# energizer's own 1,000 FE buffer is the full-bar differential.
#
# Slice 5 (0.1.5): a storage disk and a storage block are fire resistant, as upstream declares
# them (`*StorageDiskItem`/`*StorageBlockBlockItem`: `...fireResistant()`). At 26.3 that is the
# `minecraft:damage_resistant` component over `#minecraft:is_fire`, so a dropped disk or block
# in lava survives while a part (`SimpleItem`) and a vanilla diamond are destroyed. Six items
# are summoned above one contained lava pool and counted through `ctl entities 12 item` after
# sixty ticks: the three families' disks and a storage block stay (`1` each), the part and the
# diamond are gone (`0` each), and the surviving disk's own `.pos` is inside the pool.
#
# `GAME=$CONTROL_GAME tools/e2e.sh` runs the same scenario on the same Nightly without the
# packages: the first assertion fails, so the leg ends `EXIT:1`.
# `SELFTEST=1` flips the fire assertion (it must FAIL), which proves the scenario can fail.
# `FIRE_ONLY=1` runs just the slice-5 leg (a launch plus a lava pool): the red proof against a
# package without the declarations, and `FIRE_ONLY=1 SELFTEST=1` for its inverted assertion.
# `DRAIN_SELFTEST=1` flips the slice-1 drain assertion (it must FAIL), which proves that one can.
# `NEGATIVE=1` inverts the slice-3 restore assertion (it must FAIL), which proves that one can.
# `MENU_ONLY=1` runs just the slice-4 menu leg (a launch plus a handful of blocks): the red
# proof against a build without the container declaration, and `MENU_ONLY=1 MENU_NEGATIVE=1`
# for its inverted assertion. `MENU_NEGATIVE=1` alone inverts the menu's readout assertion and
# must FAIL. The bar is measured from a screenshot by `tools/bar_check.py` (filled and trough
# pixels of the 16×70 gauge), so the run proves the screen is drawn, not only that it opened.
#
# Evidence-only slice 6 (no version, no package change): `TAGS_ONLY=1` runs just the three
# carried item tags `refinedtypes:{energy,soul,source}_storage_disks`. In a cleared End arena
# one disk of each family and one part (a member of none of the tags) are given, then
# `ctl command "clear @s #refinedtypes:<tag>"` is issued per tag; the parsed `ctl inventory`
# counts assert that only that family's disk was removed and the other two families and the
# part stayed. A tag that failed to load names no items and consumes nothing, so both the
# clear reply and the counts are parsed. `TAGS_ONLY=1 TAGS_NEGATIVE=1` inverts the energy
# tag's membership assertion and must FAIL.
#
# Evidence-only slice 7 (no version, no package change): `FULL_TAGS_ONLY=1` proves
# *full* membership of the same three carried tags. Instead of one member, the leg
# enumerates all ten ids from each shipped `data/refinedtypes/tags/item/*.json`
# (the energy file uses bare strings, the soul/source files use `{id,required:false}`
# objects — both are read), gives all ten plus one disk from each of the other two
# families as keepers, clears the tag and asserts that every declared id is `0`
# while both keepers are `1`. The clear reply's parsed `.chat` must be
# `Removed 10 item(s)`, never `No items were found` (the signature of a tag that
# failed to load and consumed nothing). `FULL_TAGS_ONLY=1 TAGS_NEGATIVE=1` inverts
# one declared id and must FAIL.
#
# Evidence-only slice 8 (no version, no package change): `LOOT_ONLY=1` proves *every*
# carried block loot table. The 31 ids are enumerated from the shipped
# `data/refinedtypes/loot_table/blocks/*.json` files (each file's path is its block id,
# and each file's one entry must name that same id). In survival mode, in The End with
# a stone floor, each id is setblock at one fixed position and broken twice: with a bare
# hand (the block is in `#minecraft:mineable/pickaxe`, so `canHarvest` is false and
# `.drops` is `{}`) and with a diamond pickaxe (the table drops the block itself at
# count 1). The parsed `ctl break` `.drops` is asserted for both, one log line per id.
# Haste is given only to shorten the 31 real-time breaks; it changes break speed, never
# `canHarvest` or the drop rule. `LOOT_NEGATIVE=1` inverts one id's count (expects 2)
# and must FAIL.
#
# Evidence-only slice 9 (no version, no package change): `FULL_FIRE_ONLY=1` proves
# *every* fire-resistant declaration in game. The 60 ids are enumerated from the shipped
# `data/refinedtypes/horizon/{item,block}/*.json` whose `"components"` patch carries
# `minecraft:damage_resistant` over `#minecraft:is_fire` (30 disks + 30 storage blocks —
# this is 26.3's spelling of `Item.Properties.fireResistant()`, not the nonexistent
# `minecraft:fire_resistant`). Each id is summoned alone above the contained lava pool in
# the empty End arena, waited 60 ticks, and asserted from a parsed `ctl entities 12 item`
# reply to hold exactly one entity whose `.item.item` is that id; entities are cleared
# between ids so a survivor cannot satisfy another id's assertion. An undeclared part and
# a vanilla diamond are the outside controls (`0 alive`). One line per id, like the loot
# leg. `FIRE_NEGATIVE=1` inverts one declared id (it must burn) and must FAIL.
#
# Evidence-only slice 10 (no version, no package change): `PLAIN_ONLY=1` proves the
# complementary half of the same data — the 28 declarations that do NOT carry
# `minecraft:damage_resistant` over `#minecraft:is_fire` (27 `*_storage_part` items plus the
# `network_energizer` block item). They are enumerated by the *absence* of that component
# from the shipped `data/refinedtypes/horizon/{item,block}/*.json`, so the 28 and slice 9's 60
# partition all 88 declarations. Each id is summoned alone above the same contained lava
# pool, waited 60 ticks, and asserted from a parsed `ctl entities 12 item` reply to hold
# **zero** entities of that id; entities are cleared between ids. A declared
# `64k_energy_storage_disk` summoned in the same pool must read `1 alive` before and after
# the loop, so the 28 cannot pass vacuously on a broken pool. One line per id, like the
# 60-fire and 31-loot legs. `PLAIN_NEGATIVE=1` inverts one plain id (it must survive) and must
# FAIL.
#
# Evidence-only slice 11 (no version, no package change): `BLOCKAMOUNT_ONLY=1` proves the
# break-carry and restore of *every* storage block (slice 3 proved one, 256k energy). The 30
# storage-block ids are enumerated from the shipped `loot_table/blocks/*.json` files (all 31
# tables minus the energizer's). For each: a controller+cable+block one-block network with
# **no energizer** (so nothing draws the amount), insert a tier-appropriate amount, read the
# block's saved `Amount`, break it with a pickaxe, assert the parsed `data get entity @s
# SelectedItem` names `refinedtypes:node` and that amount, place it back and assert the newest
# `/refinedtypes info` line reads that amount over the tier's declared capacity. A freshly
# given block places 0 (the differential). Network cells, item entities and the inventory are
# cleared between ids so one block's amount cannot satisfy another's assertion. Finite tiers
# insert capacity/4; infinite inserts 5000 (`X/infinite`); creative inserts 1 but stays full
# and persists the Long.MAX_VALUE sentinel (`infinite/infinite`, no empty differential).
# `BLOCKAMOUNT_NEGATIVE=1` inverts one finite id's restored amount (expect 0) and must FAIL.
#
# Evidence-only slice 12 (no version, no package change): `DISKAMOUNT_ONLY=1` proves the
# amount carry of *every* storage disk (slice 1 proved one, 64k energy). The 30 ids are the
# values of the three shipped `data/refinedtypes/tags/item/*_storage_disks.json` files. For
# each: a controller+cable+disk-drive one-block network (no energizer, so nothing draws), give
# the disk and right-click it into the parent's drive, read the empty-network info line (a
# fresh disk reads 0/<cap> — the differential), insert a tier-appropriate amount, assert the
# newest deposit reply, and parse the `refinedtypes:stored` component the insert writes back
# onto the item in the drive's `Items` list. Then a survival break of the drive spills its
# disks as item entities — pick that disk up and parse the same component off it (the "take
# it out" proof) — and a fresh drive plus a right-click re-inserts it: the newest info line
# must read <amount>/<cap>.
# Network cells, item entities and the inventory are cleared between ids. Finite tiers insert
# capacity/4; infinite inserts 5000 (`X/infinite`); creative inserts 1, stays full and writes
# the Long.MAX_VALUE sentinel (`infinite/infinite`). `DISKAMOUNT_NEGATIVE=1` inverts one finite
# id's restored amount (expect 0) and must FAIL.
#
# Evidence-only slice 13 (no version, no package change): `DISKDRAIN_ONLY=1` proves the
# *drain*-side write-back of the ten `refinedtypes:*_energy_storage_disk` ids (slice 1 proved
# one, 64k energy; slice 12 proved the insert side for all 30). The ids are the values of the
# shipped `data/refinedtypes/tags/item/energy_storage_disks.json`. Only energy has a consumer
# at this pin — Source and Soul disks have none (§Gaps item 6) and are not drained here.
# For each id: a controller+cable+drive+energizer+soul-block network (the soul block pays the
# usage, so the disk is the only energy storage), insert cap/4, tick while the energizer draws,
# and sample the disk's `refinedtypes:stored` from the drive's `Items` twice with a tick stamp
# from the replies bracketing each sample: the fall must equal the usage from the game's own
# info line times the elapsed ticks from the replies (the equal round-trip offsets cancel).
# Then a survival break of the drive spills the disk — its own component must carry the
# drained amount. The differential: the same insert on a network with **no energizer** keeps
# the amount. Creative disks start full (Long.MAX_VALUE) and never drain, so they have no
# fresh-reads-0 differential and are recorded as such. `DISKDRAIN_NEGATIVE=1` inverts one
# finite id's drain assertion and must FAIL.
#
# Evidence-only slice 14 (no version, no package change): `BLOCKDRAIN_ONLY=1` proves the
# *drain*-side write-back of the ten `refinedtypes:*_energy_storage_block` ids (slice 1 proved
# one, 64k energy; slice 11 proved break-carry/restore for all 30, but not their drain). The ids
# are the `*_energy_storage_block` rows of the shipped `loot_table/blocks/*.json` files. Only
# energy has a consumer at this pin (§Gaps item 6), so Source and Soul blocks are not drained.
# For each id: a controller+cable+energizer+block+soul-block network (the soul block supplies
# the usage, so the block under test is the only energy store), insert cap/4, sample its saved
# `Amount` twice with a tick stamp from the replies bracketing each sample, and assert the fall
# equals the info line's usage times the replies' tick span. The block is then broken with a
# pickaxe, its carried `Amount` parsed off the drop and placed back (the drain persisted through
# the round trip). The differential: the same insert on a network with no energizer keeps the
# amount. Creative blocks start full (Long.MAX_VALUE) and never drain, so they are recorded as
# the exception. `BLOCKDRAIN_NEGATIVE=1` inverts one finite id's drain assertion and must FAIL.
#
# Top-up slice (evidence only): `MIXED_ONLY=1` puts a 64k energy disk in the parent's drive AND
# a 64k energy block on ONE network with a soul block and an energizer. The info line's capacity
# is both tiers summed (128000), one 100000 deposit lands in that combined storage, and two
# tick-stamped reads of the block's saved Amount plus the disk's component bracket the drain:
# their sum must fall by exactly the usage per tick over the replies' span (a lost write-back
# would leave one form high). Removing the energizer is the differential (the sum stays).
# `MIXED_NEGATIVE=1` inverts the combined fall and must FAIL.
#
# Parts slice (evidence only): `PARTS_ONLY=1` takes each of the 27 `*_storage_part` ids
# through the parent's recipe chain. The ids are enumerated from the shipped recipes that
# name them as ingredients, and each id is consumed by its shapeless disk recipe (the
# parent's storage housing + that exact part): the crafted output id and count are
# asserted, the part is consumed, and the part's cell replaced by a non-ingredient is the
# control. `PARTS_NEGATIVE=1` inverts the first id and must FAIL. On a hosted run the pair
# game (this port + the parent) is built by `tools/e2e-hosted.sh`; in the default run
# `SELFTEST=1` inverts the parts family first so the hosted SELFTEST leg fails fast.
#
# Extremes slice (evidence only): `MENU_EXTREMES_ONLY=1` proves the energizer menu's
# eight data slots at the limb split's edge: a creative energy disk in the parent's
# drive (stored Long.MAX_VALUE, top limb 0x7FFF - the largest a signed 16-bit read
# can take) and an infinite one (unbounded capacity). The parsed limbs are
# reassembled as u64s and the creative one must equal 9223372036854775807 exactly,
# the bar is measured full from a screenshot for both, and
# `MENU_EXTREME_NEGATIVE=1` inverts the creative top limb and must FAIL (the hosted
# SELFTEST leg reaches it via `-f selftest_name=menu-extreme`).
#
# Offline slice (product change): `MENU_OFFLINE_ONLY=1` proves the menu readout's
# `capacity == 0` branch: a controller break leaves the network offline, and the
# energizer menu then carries nothing - eight zero limbs, `stored 0/0`, an empty bar
# with its full trough - even with a charged 1000 FE buffer (upstream's inactive node
# answers 0 from both getters). The online read of the same network is the
# differential. `MENU_OFFLINE_NEGATIVE=1` inverts the capacity assertion and must
# FAIL (the hosted SELFTEST leg reaches it via `-f selftest_name=menu-offline`).
#
# Active-state slice (product change): `ENERGIZER_STATE_ONLY=1` proves the
# energizer's `active` block property against its payload across a controller
# break and restore - offline the block is `active=false` while the info line
# reads the payload's active, and after the controller is back both are active
# (the property is read from the block and written when it differs, not
# remembered from the payload). `ENERGIZER_STATE_NEGATIVE=1` inverts the restored
# assertion and must FAIL (the hosted SELFTEST leg reaches it via
# `-f selftest_name=energizer-state`).
#
# Restored-menu slice (evidence only): `MENU_RESTORED_ONLY=1` proves the readout
# after the controller returns - the differential the offline slice left open.
# On the same network the leg reads the offline menu's eight zeros, restores the
# controller and reads the menu again: the eight limbs must reassemble a
# capacity of exactly 64,000 and a stored amount in 1..1000 (the energizer's
# buffer fallback, the empty 64k block contributes 0), the reverse of the
# offline read. `MENU_RESTORED_NEGATIVE=1` inverts the capacity assertion and
# must FAIL (the hosted SELFTEST leg reaches it via
# `-f selftest_name=menu-restored`).
#
# Restored-charged slice (evidence only): `MENU_RESTORED_CHARGED_ONLY=1` proves
# the other half of that readout - the `energy.stored > 0` branch. The 64k block
# is charged to 5,000 before the controller is broken and restored, so the eight
# limbs after the restore must reassemble the block's own amount (4,300..5,000:
# the 5,000 minus the 2 FE/t the network pays over the elapsed ticks) and a
# capacity of exactly 64,000. `MENU_RESTORED_CHARGED_NEGATIVE=1` inverts the
# stored assertion and must FAIL (the hosted SELFTEST leg reaches it via
# `-f selftest_name=menu-restored-charged`).
#
# Boundary slice (evidence only): `MENU_BOUNDARY_ONLY=1` proves the readout's
# branch boundary in one continuous run - the `energy.stored > 0` branch
# (slice 22) and the buffer fallback (slice 21) were each proved, but the
# exact transition was never read. Only 60 FE is inserted, so the 2 FE/t
# drains the block to 0 within ~30 ticks: while charged the menu reads the
# block's own amount (1..60) against the 64k tier's capacity, and after
# `ctl wait 60` the block's saved Amount is 0 while the menu reads the
# energizer's buffer and still the 64k capacity. `MENU_BOUNDARY_NEGATIVE=1`
# inverts the post-drain assertion and must FAIL (the hosted SELFTEST leg
# reaches it via `-f selftest_name=menu-boundary`).
#
# Half-charge slice (evidence only): `MENU_HALF_ONLY=1` proves the gauge's
# midpoint - a 64k block charged to 32,000 (exactly half) reads 31,900..32,000
# over the 64k capacity in the menu's eight limbs, and the screenshot measures
# ~35 of 70 GUI px filled with ~35 trough. `MENU_HALF_NEGATIVE=1` asserts the
# bar reads empty and must FAIL (the hosted SELFTEST leg reaches it via
# `-f selftest_name=menu-half`).
#
# Mixed-menu slice (evidence only): `MENU_MIXED_ONLY=1` proves the energizer
# menu's readout on the combined disk+block network: with one shared 100,000
# deposit, the eight limbs reassemble 99,000..100,000 stored over exactly
# 128,000 capacity (the two 64k forms summed), and the gauge reads ~55 of 70
# GUI px. `MENU_MIXED_NEGATIVE=1` inverts the capacity assertion and must
# FAIL (the hosted SELFTEST leg reaches it via `-f selftest_name=menu-mixed`).
#
# Top-up slice (product change): `BUFFER_CARRY_ONLY=1` proves the Network
# Energizer's 1,000 FE buffer round trip - the last storage-form asymmetry
# after slice 3 carried a storage block's amount. The buffer is drained to a
# mid charge on a controller+cable+energizer+64k-block network (2 FE/t), the
# energizer is broken with a pickaxe in survival, the dropped item's
# `block_entity_data` must carry the `Buffer` it held, placing it back
# restores it (within a few ticks of drain) while a fresh item places the
# default 1000, and `BUFFER_CARRY_NEGATIVE=1` inverts the restored assertion
# and must FAIL (the hosted SELFTEST leg reaches it via
# `-f selftest_name=buffer-carry`).
#
# Top-up slice (evidence only): `ENERGIZER_CLAMP_ONLY=1` proves the buffer carry's
# two remaining branches in game - a doctored payload naming 999,999 FE places
# the full clamped 1,000/1,000 buffer (the info line and the block's saved
# Buffer), and a buffer drained to 0 rides nothing on its drop (the plain item,
# no `block_entity_data`) while the same block at a full buffer carried its
# Buffer. `ENERGIZER_CLAMP_NEGATIVE=1` inverts the clamp assertion and must FAIL
# (the hosted SELFTEST leg reaches it via `-f selftest_name=energizer-clamp`).
#
# Top-up slice (evidence only): `PAYLOAD_TYPE_ONLY=1` proves the payload reader's
# other integer branches in game - a storage block given with an `Int` Amount
# (`Amount:5000`, no `L`) restores 5,000/256,000, and a negative one (`-5L`)
# restores nothing (0/256,000 on a fresh network). `PAYLOAD_TYPE_NEGATIVE=1`
# inverts the Int restore assertion and must FAIL (the hosted SELFTEST leg
# reaches it via `-f selftest_name=payload-type`).
#
# Top-up slice (evidence only): the same payload leg proves the rest of the
# reader's type matrix in game - a `Byte` Amount (`Amount:64b`) restores
# 64/256,000, a wrong type (`Amount:"5"`, a String) is refused (0/256,000), and
# the negative block's own drop carries nothing (its raw `-5L` tag is refused by
# the same reader the drop path reads). `PAYLOAD_BYTE_NEGATIVE=1` inverts the
# Byte restore assertion and must FAIL (the hosted SELFTEST leg reaches it via
# `-f selftest_name=payload-byte`).
#
# Top-up slice (product change): `ENERGIZER_TYPE_ONLY=1` proves the energizer
# payload's integer types in game - placement reads any integer tag
# (`saved_value`), so the tick's own load must read them too: an energizer given
# with an `Int` Buffer (`Buffer:500`, no L) places 500 and still reads
# 500/1000 after a tick, with the block's saved Buffer agreeing with the info
# line. `ENERGIZER_TYPE_NEGATIVE=1` inverts that assertion and must FAIL (the
# hosted SELFTEST leg reaches it via `-f selftest_name=energizer-type`).
#
# Top-up slice (evidence only): `BUFFER_REFILL_ONLY=1` answers §Gaps item 5 -
# does the energizer's drained buffer refill from the network? On a
# controller+cable+energizer+64k-block network the empty block costs 2 FE/t, so
# the buffer drains to a mid charge; the block is then removed (usage 0, the
# buffer frozen and read), and placed back carrying its whole 64k. After 100
# ticks the buffer must read exactly the drained value - the storage covers the
# usage and nothing tops the buffer up - while the readout's energy stays
# covered (`energy .../64000`, `active`). `BUFFER_REFILL_NEGATIVE=1` asserts the
# buffer rose and must FAIL (the hosted SELFTEST leg reaches it via
# `-f selftest_name=buffer-refill`).
#
# Top-up slice (evidence only): `BUFFER_SPLIT_ONLY=1` proves the energizer's
# storage/buffer split in game - `Energizer::tick` draws the network's storage
# first and the buffer only for the shortfall. On a controller+cable+energizer+
# 64k-block network (usage 2 FE/t) insert exactly 1 FE: the tick that sees it
# takes 1 from the storage and 1 from the buffer, so the block reads 0 and the
# buffer becomes ODD - a buffer-first or storage-blind draw keeps it even. The
# buffer's fall over the replies' tick span is `usage x ticks - 1`, not
# `usage x ticks`. A second, larger insert then shows the buffer unmoved while
# the storage still covers the usage. `BUFFER_SPLIT_NEGATIVE=1` asserts the fall
# is a whole number of usage ticks (the split never happened) and must FAIL (the
# hosted SELFTEST leg reaches it via `-f selftest_name=buffer-split`).
set -euo pipefail
export LC_ALL=C

CLONE=${CLONE:-$PWD}
PORT=${PORT:-$CLONE}
CTL=${CTL:-$PORT/target/horizon-cargo/fast/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
CONTROL_GAME=${CONTROL_GAME:-$CTL}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-/tmp/opencode/refinedtypes-e2e.sock}
SELFTEST=${SELFTEST:-0}
DRAIN_SELFTEST=${DRAIN_SELFTEST:-0}
NEGATIVE=${NEGATIVE:-0}
MENU_NEGATIVE=${MENU_NEGATIVE:-0}
MENU_ONLY=${MENU_ONLY:-0}
MENU_EXTREMES_ONLY=${MENU_EXTREMES_ONLY:-0}
MENU_EXTREME_NEGATIVE=${MENU_EXTREME_NEGATIVE:-0}
MENU_OFFLINE_ONLY=${MENU_OFFLINE_ONLY:-0}
MENU_OFFLINE_NEGATIVE=${MENU_OFFLINE_NEGATIVE:-0}
ENERGIZER_STATE_ONLY=${ENERGIZER_STATE_ONLY:-0}
ENERGIZER_STATE_NEGATIVE=${ENERGIZER_STATE_NEGATIVE:-0}
MENU_RESTORED_ONLY=${MENU_RESTORED_ONLY:-0}
MENU_RESTORED_NEGATIVE=${MENU_RESTORED_NEGATIVE:-0}
MENU_RESTORED_CHARGED_ONLY=${MENU_RESTORED_CHARGED_ONLY:-0}
MENU_RESTORED_CHARGED_NEGATIVE=${MENU_RESTORED_CHARGED_NEGATIVE:-0}
MENU_BOUNDARY_ONLY=${MENU_BOUNDARY_ONLY:-0}
MENU_BOUNDARY_NEGATIVE=${MENU_BOUNDARY_NEGATIVE:-0}
MENU_HALF_ONLY=${MENU_HALF_ONLY:-0}
MENU_HALF_NEGATIVE=${MENU_HALF_NEGATIVE:-0}
MENU_MIXED_ONLY=${MENU_MIXED_ONLY:-0}
MENU_MIXED_NEGATIVE=${MENU_MIXED_NEGATIVE:-0}
BUFFER_CARRY_ONLY=${BUFFER_CARRY_ONLY:-0}
BUFFER_CARRY_NEGATIVE=${BUFFER_CARRY_NEGATIVE:-0}
ENERGIZER_CLAMP_ONLY=${ENERGIZER_CLAMP_ONLY:-0}
ENERGIZER_CLAMP_NEGATIVE=${ENERGIZER_CLAMP_NEGATIVE:-0}
PAYLOAD_TYPE_ONLY=${PAYLOAD_TYPE_ONLY:-0}
PAYLOAD_TYPE_NEGATIVE=${PAYLOAD_TYPE_NEGATIVE:-0}
PAYLOAD_BYTE_NEGATIVE=${PAYLOAD_BYTE_NEGATIVE:-0}
ENERGIZER_TYPE_ONLY=${ENERGIZER_TYPE_ONLY:-0}
ENERGIZER_TYPE_NEGATIVE=${ENERGIZER_TYPE_NEGATIVE:-0}
BUFFER_REFILL_ONLY=${BUFFER_REFILL_ONLY:-0}
BUFFER_REFILL_NEGATIVE=${BUFFER_REFILL_NEGATIVE:-0}
BUFFER_SPLIT_ONLY=${BUFFER_SPLIT_ONLY:-0}
BUFFER_SPLIT_NEGATIVE=${BUFFER_SPLIT_NEGATIVE:-0}
FIRE_ONLY=${FIRE_ONLY:-0}
TAGS_ONLY=${TAGS_ONLY:-0}
TAGS_NEGATIVE=${TAGS_NEGATIVE:-0}
FULL_TAGS_ONLY=${FULL_TAGS_ONLY:-0}
LOOT_ONLY=${LOOT_ONLY:-0}
LOOT_NEGATIVE=${LOOT_NEGATIVE:-0}
FULL_FIRE_ONLY=${FULL_FIRE_ONLY:-0}
FIRE_NEGATIVE=${FIRE_NEGATIVE:-0}
PLAIN_ONLY=${PLAIN_ONLY:-0}
PLAIN_NEGATIVE=${PLAIN_NEGATIVE:-0}
BLOCKAMOUNT_ONLY=${BLOCKAMOUNT_ONLY:-0}
BLOCKAMOUNT_NEGATIVE=${BLOCKAMOUNT_NEGATIVE:-0}
DISKAMOUNT_ONLY=${DISKAMOUNT_ONLY:-0}
DISKAMOUNT_NEGATIVE=${DISKAMOUNT_NEGATIVE:-0}
DISKDRAIN_ONLY=${DISKDRAIN_ONLY:-0}
DISKDRAIN_NEGATIVE=${DISKDRAIN_NEGATIVE:-0}
DISKDRAIN_PROBE=${DISKDRAIN_PROBE:-0}
BLOCKDRAIN_ONLY=${BLOCKDRAIN_ONLY:-0}
BLOCKDRAIN_NEGATIVE=${BLOCKDRAIN_NEGATIVE:-0}
BLOCKDRAIN_PROBE=${BLOCKDRAIN_PROBE:-0}
MIXED_ONLY=${MIXED_ONLY:-0}
MIXED_NEGATIVE=${MIXED_NEGATIVE:-0}
PARTS_ONLY=${PARTS_ONLY:-0}
PARTS_NEGATIVE=${PARTS_NEGATIVE:-0}
KEEP=${KEEP:-0}
WORLD=RefinedTypesE2E
ENERGIZER=43
DISK_DRIVE=42

# The hosted SELFTEST leg's `-f selftest_name=menu-extreme` re-derives this slice's
# inversion: the extremes leg alone, its top-limb assertion inverted.
if [ "$SELFTEST" = menu-extreme ]; then
    MENU_EXTREMES_ONLY=1
    MENU_EXTREME_NEGATIVE=1
fi

# The hosted SELFTEST leg's `-f selftest_name=menu-offline` re-derives this slice's
# inversion: the offline leg alone, its capacity assertion inverted.
if [ "$SELFTEST" = menu-offline ]; then
    MENU_OFFLINE_ONLY=1
    MENU_OFFLINE_NEGATIVE=1
fi

# The hosted SELFTEST leg's `-f selftest_name=energizer-state` re-derives this
# slice's inversion: the active-state leg alone, its restored assertion inverted.
if [ "$SELFTEST" = energizer-state ]; then
    ENERGIZER_STATE_ONLY=1
    ENERGIZER_STATE_NEGATIVE=1
fi

# The hosted SELFTEST leg's `-f selftest_name=menu-restored` re-derives this
# slice's inversion: the restored-menu leg alone, its capacity assertion
# inverted.
if [ "$SELFTEST" = menu-restored ]; then
    MENU_RESTORED_ONLY=1
    MENU_RESTORED_NEGATIVE=1
fi

# The hosted SELFTEST leg's `-f selftest_name=menu-restored-charged` re-derives
# this slice's inversion: the restored-charged leg alone, its stored assertion
# inverted.
if [ "$SELFTEST" = menu-restored-charged ]; then
    MENU_RESTORED_CHARGED_ONLY=1
    MENU_RESTORED_CHARGED_NEGATIVE=1
fi

# The hosted SELFTEST leg's `-f selftest_name=menu-boundary` re-derives this
# slice's inversion: the boundary leg alone, its post-drain assertion inverted.
if [ "$SELFTEST" = menu-boundary ]; then
    MENU_BOUNDARY_ONLY=1
    MENU_BOUNDARY_NEGATIVE=1
fi

# The hosted SELFTEST leg's `-f selftest_name=menu-half` re-derives this
# slice's inversion: the half-charged gauge leg alone, its bar assertion
# inverted (the bar must read empty, which it cannot at half charge).
if [ "$SELFTEST" = menu-half ]; then
    MENU_HALF_ONLY=1
    MENU_HALF_NEGATIVE=1
fi

# The hosted SELFTEST leg's `-f selftest_name=menu-mixed` re-derives this
# slice's inversion: the mixed-menu leg alone, its capacity assertion inverted
# (the disk+block sum must read 128,000, so "not 128,000" cannot hold).
if [ "$SELFTEST" = menu-mixed ]; then
    MENU_MIXED_ONLY=1
    MENU_MIXED_NEGATIVE=1
fi

# The hosted SELFTEST leg's `-f selftest_name=buffer-carry` re-derives this
# slice's inversion: the buffer-carry leg alone, its restored-buffer
# assertion inverted (the restored buffer must read the default 1000).
if [ "$SELFTEST" = buffer-carry ]; then
    BUFFER_CARRY_ONLY=1
    BUFFER_CARRY_NEGATIVE=1
fi

# The hosted SELFTEST leg's `-f selftest_name=energizer-clamp` re-derives this
# slice's inversion: the clamp leg alone, its clamp assertion inverted (the
# saved Buffer must read less than the full 1,000).
if [ "$SELFTEST" = energizer-clamp ]; then
    ENERGIZER_CLAMP_ONLY=1
    ENERGIZER_CLAMP_NEGATIVE=1
fi

# The hosted SELFTEST leg's `-f selftest_name=payload-type` re-derives this
# slice's inversion: the payload leg alone, its Int restore assertion inverted.
if [ "$SELFTEST" = payload-type ]; then
    PAYLOAD_TYPE_ONLY=1
    PAYLOAD_TYPE_NEGATIVE=1
fi

# The hosted SELFTEST leg's `-f selftest_name=payload-byte` re-derives this
# slice's inversion: the payload leg alone, its Byte restore assertion inverted.
if [ "$SELFTEST" = payload-byte ]; then
    PAYLOAD_TYPE_ONLY=1
    PAYLOAD_BYTE_NEGATIVE=1
fi

# The hosted SELFTEST leg's `-f selftest_name=energizer-type` re-derives this
# slice's inversion: the energizer-type leg alone, its Int Buffer assertion inverted.
if [ "$SELFTEST" = energizer-type ]; then
    ENERGIZER_TYPE_ONLY=1
    ENERGIZER_TYPE_NEGATIVE=1
fi

# The hosted SELFTEST leg's `-f selftest_name=buffer-refill` re-derives this
# slice's inversion: the buffer-refill leg alone, its no-refill assertion inverted
# (the buffer must have risen, which it does not).
if [ "$SELFTEST" = buffer-refill ]; then
    BUFFER_REFILL_ONLY=1
    BUFFER_REFILL_NEGATIVE=1
fi

# The hosted SELFTEST leg's `-f selftest_name=buffer-split` re-derives this
# slice's inversion: the buffer-split leg alone, its storage-credit assertion
# inverted (the buffer's fall must be a whole number of usage ticks, which the
# one 1-FE tick makes impossible).
if [ "$SELFTEST" = buffer-split ]; then
    BUFFER_SPLIT_ONLY=1
    BUFFER_SPLIT_NEGATIVE=1
fi

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL (eval \"\$(tools/build-game.sh)\")" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME (eval \"\$(tools/build-game.sh)\")" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }

# A hosted run (the workflow exports LAUNCHER) builds a one-mod game from this branch, and
# this port cannot load without its parent; tools/e2e-hosted.sh builds the pair there. It
# runs before the scratch-home exports below so the launcher sees the workflow's data dir.
HOSTED_DATA_HOME=${XDG_DATA_HOME:-}
HOSTED_CONFIG_HOME=${XDG_CONFIG_HOME:-}
if [ -n "${LAUNCHER:-}" ]; then
    # shellcheck source=tools/e2e-hosted.sh
    . "$PORT/tools/e2e-hosted.sh"
    hosted_prepare_two_mod || exit 1
fi

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/refinedtypes-home.XXXXXX)
export HORIZON_HOME=$SCRATCH/game
export HORIZON_LAUNCHER_HOME=$SCRATCH/launcher
export XDG_DATA_HOME=$SCRATCH/data
export XDG_CONFIG_HOME=$SCRATCH/config
export HORIZON_NO_AUDIO=1
mkdir -p "$(dirname "$SOCK")" "$XDG_CONFIG_HOME"
rm -f "$SOCK"

ctl() {
    local rc=0
    "$CTL" --socket "$SOCK" "$@" || rc=$?
    [ "$rc" -eq 0 ] || echo "  (ctl exit $rc: $*)" >&2
    return "$rc"
}
say() { ctl chat "/$1" >/dev/null; }
fail() { echo "FAIL: $*" >&2; ctl logs --lines 40 >&2 || true; exit 1; }

# The non-null slots of the container at a position, as JSON.
slots() { ctl container "$1" "$2" "$3" | jq -c '[.slots[] | select(. != null)]'; }
# How many of ITEM the player carries.
count_of() {
    ctl inventory | jq -r --arg item "$1" \
        '[((.hotbar // [])[] | select(.item == $item) | .count), ((.main // [])[] | select(.item == $item) | .count)] | add // 0'
}
block() { ctl block "$1" "$2" "$3" | jq -r '.state'; }
expect_state() { # expect_state X Y Z TEXT
    local got
    got=$(block "$1" "$2" "$3")
    case "$got" in
        *"$4"*) ;;
        *) fail "the block at $1,$2,$3 is $got, expected $4" ;;
    esac
    echo "  block($1,$2,$3): $got"
}
# The /refinedtypes info line for a position.
info() { # info X Y Z
    say "refinedtypes info $1 $2 $3"
    ctl wait 4 >/dev/null
    ctl messages 6 | jq -r '.chat[]' | grep -m1 -E 'Refined Types network|No Refined Storage' || true
}
# The /refinedtypes menu line for a position (the menu's data slots, read back).
menu() { # menu X Y Z
    say "refinedtypes menu $1 $2 $3"
    ctl wait 4 >/dev/null
    ctl messages 6 | jq -r '.chat[]' | grep -m1 -E 'Menu at|No Refined Storage' || true
}
# Right-click the block at X Y Z from the stance two blocks away and require the
# container screen. A right-click is occasionally lost under load (the class
# `disk_into_drive` and `place_item` retry), so any open screen is closed, the
# stance re-asserted and the click retried, echoing what each attempt left.
open_menu() { # open_menu X Y Z WHAT
    local x=$1 y=$2 z=$3 what=$4 tries=0 screen reply
    while [ "$tries" -lt 4 ]; do
        ctl close >/dev/null 2>&1 || true
        ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 2)).5" >/dev/null
        ctl wait 6
        reply=$(ctl interact "$x" "$y" "$z" 2>&1) || true
        ctl wait 8
        screen=$(ctl screen)
        if [ "$(jq -r '.screen' <<<"$screen")" = container ]; then
            return 0
        fi
        tries=$((tries + 1))
        echo "  $what at $x $y $z: attempt $tries left $(jq -c '{screen, container}' <<<"$screen") (interact: $(head -c 160 <<<"$reply"))" >&2
    done
    fail "could not open $what at $x $y $z: $(ctl screen | jq -c '{screen, container}')"
}
expect_info() { # expect_info X Y Z TEXT
    local line
    line=$(info "$1" "$2" "$3")
    echo "  info($1,$2,$3): $line"
    case "$line" in
        *"$4"*) ;;
        *) fail "expected /refinedtypes info to say '$4', got '$line'" ;;
    esac
}
# A family's stored amount out of the info line ("energy 5000/64000" -> 5000).
stored() { # stored X Y Z FAMILY
    info "$1" "$2" "$3" | sed -n "s/.* $4 \([0-9]*\)\/.*/\1/p" | head -1
}
# The energizer's own buffer out of one info line ("... energizer 740/1000 active").
buffer_of() { # buffer_of INFO_LINE
    sed -n 's/.* energizer \([0-9]*\)\/1000.*/\1/p' <<<"$1" | head -1
}
# The last /refinedtypes feedback line in chat.
last_reply() { ctl messages 6 | jq -r '.chat[]' | grep -m1 -E 'Deposited|The network took|network is offline|No Refined Storage' || true; }
# A deposit, with its reply.
deposit() { # deposit X Y Z FAMILY AMOUNT
    say "refinedtypes insert $1 $2 $3 $4 $5"
    ctl wait 4 >/dev/null
    last_reply
}
# How many of ITEM the player carries.
inv_count() { ctl inventory | jq -r --arg item "$1" '.counts[$item] // 0'; }
# The End has endermen, and a death in a survival leg loses the inventory mid-scenario.
undying() {
    ctl command "effect give @s minecraft:resistance 900 4 true" >/dev/null
    ctl command "effect give @s minecraft:regeneration 900 4 true" >/dev/null
}
# survival, an empty inventory and a pickaxe in hand (the block needs one to drop).
tool_up() {
    ctl command "gamemode survival @s" >/dev/null
    undying
    ctl command "clear @s" >/dev/null
    ctl command "item replace entity @s hotbar.0 with minecraft:diamond_pickaxe" >/dev/null
    ctl select 1 >/dev/null
    ctl wait 4
}
# pickup ITEM X Y Z: pick up the item a break just dropped and hold it. `ctl tp` onto the
# item entity's own reported position (never `ctl collect`: it *walks*, and a walk off the
# arena is a 35-block fall — HANDOVER §9c). An item that lands in the main inventory is moved
# into the hotbar with vanilla's own `/item replace … from entity`, the same stack and
# payload, never a copy.
pickup() { # pickup ITEM X Y Z
    local tries=0 drop slot main k dx dy dz near
    ctl wait 10
    while [ "$tries" -lt 6 ] && [ "$(inv_count "$1")" -lt 1 ]; do
        drop=$(ctl entities 12 item |
            jq -r --arg id "$1" '[.entities[] | select(.item.item == $id) | .pos] | first // empty | @csv')
        # A drop that drifted or was flung further than 12 blocks is still ours: widen once.
        [ -n "$drop" ] || drop=$(ctl entities 48 item |
            jq -r --arg id "$1" '[.entities[] | select(.item.item == $id) | .pos] | first // empty | @csv')
        if [ -n "$drop" ]; then
            IFS=, read -r dx dy dz <<<"$drop"
            echo "  the drop lies at $drop"
            ctl tp "$dx" "$dy" "$dz" >/dev/null
        else
            # The drop is not listed (a crowded reply, or a query that missed it): stand
            # in the block space it came from, where the item is, not a block away.
            # (The old fallback passed the coordinates in the wrong order: y was X.)
            ctl tp "$2.5" "$3" "$4.5" >/dev/null
        fi
        ctl wait 20
        tries=$((tries + 1))
    done
    if [ "$(inv_count "$1")" -lt 1 ]; then
        # The pickup physics did not take a drop that is there (measured hosted: the item
        # stays beside the player, and /data modify refuses a player's synthetic
        # SelectedItem). Move the dropped stack into a hotbar slot with vanilla's own
        # /item command (a dropped item's stack is its `contents` slot), and remove the
        # entity only when that worked, so it cannot be picked up later and counted twice.
        local ireply
        ireply=$(ctl command "item replace entity @s hotbar.1 from entity @e[type=item,limit=1,sort=nearest,nbt={Item:{id:\"$1\"}}] contents")
        case "$ireply" in
            *Replaced*)
                ctl command "kill @e[type=item,nbt={Item:{id:\"$1\"}}]" >/dev/null
                ctl wait 6 ;;
            *) echo "  the /item fallback did not take $1: $ireply" >&2 ;;
        esac
    fi
    if [ "$(inv_count "$1")" -lt 1 ]; then
        near=$(ctl entities 12 item | jq -c '[.entities[] | {id, item: .item.item, pos}] | .[0:12]' 2>/dev/null || true)
        fail "$1 did not reach the inventory after the break: $(ctl inventory | jq -c '{counts, hotbar}' | head -c 400) near=$near"
    fi
    slot=$(ctl inventory | jq -r --arg i "$1" '[.hotbar[] | select(.item == $i) | .slot] | .[0] // ""')
    if [ -z "$slot" ]; then
        main=$(ctl inventory | jq -r --arg i "$1" '[.main[] | select(.item == $i) | .slot] | .[0] // ""')
        [ -n "$main" ] \
            || fail "$1 is in the inventory but in neither the hotbar nor the main slots: $(ctl inventory | jq -c '{counts, hotbar, main}' | head -c 500)"
        for k in "$((main - 9))" "$main"; do
            ctl command "item replace entity @s hotbar.1 from entity @s inventory.$k" >/dev/null
            ctl wait 6
            slot=$(ctl inventory | jq -r --arg i "$1" '[.hotbar[] | select(.item == $i) | .slot] | .[0] // ""')
            [ -n "$slot" ] && break
        done
    fi
    [ -n "$slot" ] || fail "could not move $1 into the hotbar: $(ctl inventory | jq -c '{counts, hotbar}' | head -c 400)"
    tries=0
    while [ "$tries" -lt 3 ]; do
        slot=$(ctl inventory | jq -r --arg i "$1" '[.hotbar[] | select(.item == $i) | .slot] | .[0] // ""')
        [ -z "$slot" ] && break
        ctl select $((slot + 1)) >/dev/null
        ctl wait 6
        [ "$(ctl inventory | jq -r '.held.item // ""')" = "$1" ] && break
        tries=$((tries + 1))
    done
    [ "$(ctl inventory | jq -r '.held.item // ""')" = "$1" ] \
        || fail "$1 is not in hand after selecting slot $slot: $(ctl inventory | jq -c '{counts, hotbar, held}' | head -c 500)"
    # (The old line passed the coordinates in the wrong order: y was X.)
    ctl tp "$2.5" "$3" "$(($4 + 1)).5" >/dev/null
    ctl wait 4
}
# place_item X Y Z ITEM: place ITEM from the hotbar at an empty position, two blocks away,
# and assert the block is there. A refused click keeps the stack, so the attempt is retried.
# Is the player within RADIUS (x/z) of X,Z? A place needs a visible face in reach.
player_near() { # player_near X Z RADIUS
    ctl state | jq -r --argjson x "$1" --argjson z "$2" --argjson r "$3" \
        '(.player.position[0] - $x) as $dx | (.player.position[2] - $z) as $dz | (($dx * $dx + $dz * $dz) <= ($r * $r))' \
        | grep -qx true
}

place_item() { # place_item X Y Z ITEM
    local i name reply stray sx sy sz
    local x=$1 y=$2 z=$3 item=$4
    for i in 1 2 3; do
        ctl tp "$x.5" "$y" "$((z + 2)).5" >/dev/null
        ctl wait 6
        # The server can correct a teleport ("moved wrongly!") or knock the player
        # back, and `place` then answers "no visible face … in reach" for every
        # retry (measured run 50203166382: slice 11's 25th id found the player 10
        # blocks away). Re-assert the position through the server-side command and
        # prove it before clicking.
        if ! player_near "$x" "$z" 4; then
            ctl command "tp @s $x.5 $y $((z + 2)).5" >/dev/null
            ctl wait 6
        fi
        player_near "$x" "$z" 4 \
            || fail "the player is not near $x,$y,$((z + 2)) to place $item: $(ctl state | jq -c '.player.position')"
        # The End has endermen, and a mob (or a stray drop) standing in the target cell makes
        # the server refuse the click: "the block did not change (blocked by an entity, or the
        # item cannot be placed)" (measured: run 50742832935 failed three attempts at an air
        # cell with the player in reach). The arena is a test box, so clearing non-player
        # entities from that one cell before clicking removes noise, not gameplay.
        ctl command "execute in minecraft:the_end run kill @e[type=!player,x=$x,y=$y,z=$z,dx=1,dy=2,dz=1]" >/dev/null
        # Select by id, never a stale slot number: the item can slip to another slot
        # between the pickup and this click.
        ctl select "$item" >/dev/null 2>&1 || true
        ctl wait 2
        [ "$(ctl inventory | jq -r '.held.item // ""')" = "$item" ] \
            || echo "  place attempt $i: $item is not held ($(ctl inventory | jq -c '{counts, held}'))"
        # Keep the reply: on a failure it carries inventory_change and the reason.
        reply=$(ctl place "$x" "$y" "$z" --item "$item" 2>&1 || true)
        echo "  place attempt $i reply: $(head -c 400 <<<"$reply")"
        ctl wait 8
        name=$(ctl block "$x" "$y" "$z" | jq -r '.block // empty')
        if [ "$name" = "$item" ]; then
            echo "  placed $item at $x,$y,$z"
            return 0
        fi
        echo "  place attempt $i at $x,$y,$z left '$name' ($(ctl inventory | jq -c '.counts'))"
        # A click that consumed the item but left the target air placed it against
        # another face: find it in the box around the target, break it, take it back.
        if [ "$(inv_count "$item")" -lt 1 ]; then
            stray=$(ctl blocks "$((x - 3))" "$((y - 2))" "$((z - 3))" "$((x + 3))" "$((y + 3))" "$((z + 3))" \
                | jq -r --arg i "$item" '[.blocks[] | select(.[3] | startswith($i)) | .[0:3]] | first // empty | @csv')
            if [ -n "$stray" ]; then
                echo "  the consumed $item was placed at $stray; breaking it back"
                IFS=, read -r sx sy sz <<<"$stray"
                ctl break "$sx" "$sy" "$sz" --timeout 90 >/dev/null || true
                pickup "$item" "$sx" "$sy" "$sz"
            fi
        fi
        ctl wait 10
    done
    fail "the item $item did not place at $x,$y,$z: $(ctl state | jq -c '.player.position') inventory=$(ctl inventory | jq -c '{counts, held}') near=$(ctl entities 24 item | jq -c '[.entities[] | {id, item: .item.item, pos}] | .[0:8]')"
}

cleanup() {
    local status=$?
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    if [ "$KEEP" = 1 ]; then
        echo "kept scratch: $SCRATCH" >&2
    else
        rm -rf "$SCRATCH" 2>/dev/null || true
    fi
    echo "EXIT:$status"
}
trap cleanup EXIT

launch() {
    rm -f "$SOCK"
    cd "$SCRATCH"
    "$CTL" --socket "$SOCK" launch \
        --game "$GAME" --world "$WORLD" --seed 20261105 --creative --offscreen --wait \
        --resources "$RES" >/dev/null
    ctl wait-ready 200
    ctl wait 40
}

# The first launch only: a stone floor and a clear volume in The End.
arena() {
    ctl command "execute in minecraft:the_end run tp @s 40.5 64 3.5"
    local loaded=false
    for _ in $(seq 1 120); do
        ctl wait 5
        if [ "$(ctl block 40 63 0 | jq -r '.loaded // false')" = true ]; then
            loaded=true
            break
        fi
    done
    [ "$loaded" = true ] || fail "the End arena chunk never loaded"
    ctl command "execute in minecraft:the_end run fill 32 63 -8 56 63 24 minecraft:stone"
    ctl command "execute in minecraft:the_end run fill 32 64 -8 56 74 24 minecraft:air"
    ctl command "execute in minecraft:the_end run kill @e[type=item]"
    ctl wait 20
}

menu_section() {
    echo "== slice 4: the Network Energizer's menu, and the readout it carries =="
    # Gap 4 / deviation 4. Upstream's only menu is the energizer's (`NetworkEnergizerContainerMenu`,
    # `NetworkEnergizerScreen`, an energy bar drawn from `NetworkEnergizerEnergyInfo`); storage
    # blocks have none. A 256k network takes 5,000, the block is used, and the port's menu opens with
    # the readout in its data slots: the stored amount and the capacity, four 16-bit limbs each (a
    # data slot is a `short` on the wire, so a `u64` cannot ride in one).
    ctl command "execute in minecraft:the_end run setblock 36 64 2 refinedstorage:controller"
    ctl command "execute in minecraft:the_end run setblock 37 64 2 refinedstorage:cable"
    ctl command "execute in minecraft:the_end run setblock 38 64 2 refinedtypes:256k_energy_storage_block"
    ctl command "execute in minecraft:the_end run setblock 39 64 2 refinedtypes:network_energizer"
    ctl wait 16
    expect_state 39 64 2 'refinedtypes:network_energizer'
    expect_info 39 64 2 "online (1 storage, 1 energizer, 1 controller, 0 drive, 0 grid)"
    REPLY=$(deposit 39 64 2 energy 5000)
    echo "  deposit: $REPLY"
    case "$REPLY" in
        *"Deposited 5000 energy"*) ;;
        *) fail "the 256k block on the menu network did not take the 5000: $REPLY" ;;
    esac
    ctl command "execute in minecraft:the_end run tp @s 39.5 64 4.5" >/dev/null
    ctl wait 4
    ctl interact 39 64 2
    ctl wait 8
    SCREEN=$(ctl screen)
    echo "  screen: $(echo "$SCREEN" | jq -c '{screen, container, title: (.title // [] | map(.text) | join("")), slots: (.slots | length)}')"
    [ "$(echo "$SCREEN" | jq -r '.screen')" = container ] \
        || fail "using the energizer did not open a menu: $(echo "$SCREEN" | jq -c '{screen, container}')"
    # The menu a mod opens itself (`PlayerRef::open_menu`) names no block position to the
    # client, so `container` there is a sentinel: the menu type's title and the slot count are
    # the assertion (the port's menu, the player's 36 slots and no container slot).
    [ "$(echo "$SCREEN" | jq -r '.title // [] | map(.text) | join("")')" = "Network Energizer" ] \
        || fail "the menu's title is not the block's: $(echo "$SCREEN" | jq -c '.title')"
    # The one declared container slot is hidden by the port's screen, so the server's menu does not
    # have it either: every slot the screen lists is the player's.
    [ "$(echo "$SCREEN" | jq -r '[.slots[].slot | select(. >= 300)] | length')" = 0 ] \
        || fail "the menu has a container slot the screen hides: $(echo "$SCREEN" | jq -c '[.slots[].slot]')"

    MENU=$(menu 39 64 2)
    echo "  menu: $MENU"
    SLOTS=$(sed -n 's/.*data slots \[\([^]]*\)\].*/\1/p' <<<"$MENU")
    [ -n "$SLOTS" ] || fail "/refinedtypes menu printed no data slots: $MENU"
    read -r S0 S1 S2 S3 C0 C1 C2 C3 <<<"$(tr ',' ' ' <<<"$SLOTS")"
    STORED_READ=$(sed -n 's/.*stored \([0-9,]*\)\/.*/\1/p' <<<"$MENU" | tr -d ,)
    CAP_READ=$(sed -n 's/.*stored [0-9,]*\/\([0-9,]*\).*/\1/p' <<<"$MENU" | tr -d ,)
    echo "  readout: stored=$STORED_READ capacity=$CAP_READ limbs=($S0 $S1 $S2 $S3 | $C0 $C1 $C2 $C3)"
    # 5,000 deposited, then the network pays its usage while the menu is open (the 256k
    # tier's 4 FE/t, `Config`'s ladder) for the ticks the reads take: the readout is the last
    # tick's, so it trails the deposit. Two checks: it never exceeds what was deposited, and
    # it agrees with `/refinedtypes info` — a different reading of the same amount (the
    # block's payload against the menu's data slots) — to within a few ticks' usage.
    [ "$STORED_READ" -le 5000 ] && [ "$STORED_READ" -ge 4000 ] \
        || fail "the menu does not hold the deposited 5000: $STORED_READ ($MENU)"
    LIVE=$(stored 39 64 2 energy)
    echo "  info just after the readout: $LIVE"
    [ -n "$LIVE" ] || fail "the info line has no energy amount: $(info 39 64 2)"
    # The two readings are a few ticks apart by construction (two chat round-trips) while the
    # network pays 4 FE/t, so they agree to within 100 FE (25 ticks). A slot that held the
    # capacity instead, or a limb in the wrong place, is off by thousands.
    [ $((LIVE - STORED_READ)) -le 100 ] && [ $((STORED_READ - LIVE)) -le 100 ] \
        || fail "the menu reads $STORED_READ while the network reads $LIVE: the slots are not the amount"
    [ "$S0" = "$STORED_READ" ] && [ "$S1$S2$S3" = "000" ] \
        || fail "the stored amount is not the slots' low limb: ($S0 $S1 $S2 $S3) for $STORED_READ"
    [ "$CAP_READ" = 256000 ] || fail "the menu's capacity is not the network's: $CAP_READ"
    # 256,000 = 0x3E800: the low limb is 59,392 and the next one 3, exactly what the 16-bit split
    # leaves — which a single slot could not have carried.
    [ "$C0" = 59392 ] && [ "$C1" = 3 ] && [ "$C2" = 0 ] && [ "$C3" = 0 ] \
        || fail "the capacity is not split into 16-bit limbs: ($C0 $C1 $C2 $C3) for $CAP_READ"
    if [ "$MENU_NEGATIVE" = 1 ]; then
        echo "(menu-negative: asserting the menu reads 0, which must fail)"
        [ "$STORED_READ" = 0 ] \
            || fail "MENU_NEGATIVE: the menu reads $STORED_READ for a 5000 network, so the assertion is alive"
        echo "MENU_NEGATIVE unexpectedly saw an empty menu"
        exit 0
    fi
    GUI=$(ctl ui | jq -r '"\(.gui_size[0]) \(.gui_size[1])"')
    # A hosted leg exports the frames (SHOT_DIR is artifact-collected); a local run keeps
    # them in the scratch home. The pixel counter reads whichever path was written.
    local shotdir=${SHOT_DIR:-$SCRATCH}
    mkdir -p "$shotdir"
    SHOT=$shotdir/bar-5000.png
    ctl screenshot "$SHOT" >/dev/null || fail "no screenshot of the open menu"
    read -r SMALL SMALL_TROUGH <<<"$(python3 "$PORT/tools/bar_check.py" "$SHOT" $GUI)" \
        || fail "the screenshot could not be read"
    echo "  bar at $STORED_READ/$CAP_READ: $SMALL of 70 GUI px filled, $SMALL_TROUGH dark (the trough)"
    awk -v f="$SMALL" 'BEGIN { exit !(f <= 4) }' \
        || fail "the bar is not nearly empty for $STORED_READ/$CAP_READ: $SMALL px"
    # The trough is drawn even where the fill is not, so this proves the bar is on the screen
    # at all, not that a light panel was measured.
    awk -v d="$SMALL_TROUGH" 'BEGIN { exit !(d >= 60) }' \
        || fail "the bar is not drawn for $STORED_READ/$CAP_READ: $SMALL_TROUGH dark px"
    ctl close
    ctl wait 6
    [ "$(ctl screen | jq -r '.screen')" = playing ] \
        || fail "closing the menu did not return to the game: $(ctl screen | jq -c '.screen')"

    # The differential, in the same slot engine: a network with nothing but the energizer (its own
    # 1000 FE buffer, no storage) reads 1000 of 1000 — a full bar. If the fraction never crossed the
    # data slots, both networks would draw the same bar.
    ctl command "execute in minecraft:the_end run setblock 47 64 2 refinedstorage:controller"
    ctl command "execute in minecraft:the_end run setblock 48 64 2 refinedstorage:cable"
    ctl command "execute in minecraft:the_end run setblock 49 64 2 refinedtypes:network_energizer"
    ctl wait 16
    expect_info 49 64 2 "online (0 storage, 1 energizer, 1 controller, 0 drive, 0 grid)"
    open_menu 49 64 2 "the buffer-only energizer's menu"
    MENU=$(menu 49 64 2)
    echo "  menu (buffer only): $MENU"
    case "$MENU" in
        *"stored 1,000/1,000"*) ;;
        *) fail "the buffer-only energizer's readout is not 1000/1000: $MENU" ;;
    esac
    SHOT=$shotdir/bar-buffer.png
    ctl screenshot "$SHOT" >/dev/null || fail "no screenshot of the buffer-only menu"
    read -r FULL FULL_TROUGH <<<"$(python3 "$PORT/tools/bar_check.py" "$SHOT" $GUI)" \
        || fail "the screenshot could not be read"
    echo "  bar at 1000/1000: $FULL of 70 GUI px filled (the 5000/256000 one was $SMALL)"
    awk -v f="$FULL" 'BEGIN { exit !(f >= 60) }' \
        || fail "the bar is not full for 1000/1000: $FULL px"
    ctl close
    ctl wait 6

}

# --- slice 18 (top-up): the menu readout at the extremes ---------------------
# Slice 4 proved the eight data slots at 4,848/256,000 and 1,000/1,000. The limb
# split's unexercised edge is the top limb: a creative store is Long.MAX_VALUE =
# 0x7FFF_FFFF_FFFF_FFFF (top limb 0x7FFF = 32767, the largest value a signed
# 16-bit read can still take), and an infinite store is unbounded (its capacity
# is the same sentinel, its amount grows on insert).
CREATIVE_EXTREME=9223372036854775807

# The u64 a run of 16-bit menu limbs holds, as runtime::unlimbs reads it (low
# limb first, each masked to 16 bits). Python, because a top limb above
# i64::MAX's bit would wrap in bash's signed arithmetic - the exact misread this
# leg exists to rule out.
reassemble() { # reassemble S0 S1 S2 S3
    python3 - "$@" <<'PY'
import sys
value = 0
for index, limb in enumerate(sys.argv[1:5]):
    value |= (int(limb) & 0xFFFF) << (index * 16)
print(value)
PY
}

# The energizer's eight data slots out of a /refinedtypes menu line, into
# S0..S3 (stored) and C0..C3 (capacity).
menu_limbs() { # menu_limbs MENU_LINE
    local slots
    slots=$(sed -n 's/.*data slots \[\([^]]*\)\].*/\1/p' <<<"$1")
    [ -n "$slots" ] || return 1
    read -r S0 S1 S2 S3 C0 C1 C2 C3 <<<"$(tr ',' ' ' <<<"$slots")"
}

menu_extremes_section() {
    echo "== slice 18 (top-up): the Network Energizer's menu readout at the extremes =="
    local line stored_read cap_read live shotdir shot gui filled trough reply
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null

    # The creative disk in the parent's drive: stored Long.MAX_VALUE and an
    # unbounded capacity. A creative tier costs 0 FE/t, so nothing drains and
    # the readout is exact.
    ctl command "execute in minecraft:the_end run setblock 36 64 4 refinedstorage:controller"
    ctl command "execute in minecraft:the_end run setblock 37 64 4 refinedstorage:cable"
    ctl command "execute in minecraft:the_end run setblock 38 64 4 refinedstorage:disk_drive"
    ctl command "execute in minecraft:the_end run setblock 39 64 4 refinedtypes:network_energizer"
    ctl wait 16
    expect_info 39 64 4 "online (0 storage, 1 energizer, 1 controller, 1 drive, 0 grid)"
    ctl give refinedtypes:creative_energy_storage_disk 1 >/dev/null
    ctl wait 4
    ctl command "execute in minecraft:the_end run tp @s 38.5 64 6.5" >/dev/null
    ctl wait 4
    disk_into_drive refinedtypes:creative_energy_storage_disk 38 64 4 \
        || fail "the creative disk stayed in the hand after the drive click"
    slots 38 64 4 | jq -e '[.[] | select(.item == "refinedtypes:creative_energy_storage_disk")] | length == 1' >/dev/null \
        || fail "the parent's drive does not hold the creative disk: $(slots 38 64 4)"
    expect_info 39 64 4 "energy infinite/infinite"
    open_menu 39 64 4 "the creative-store energizer's menu"
    line=$(menu 39 64 4)
    echo "  menu (creative): $line"
    menu_limbs "$line" || fail "/refinedtypes menu printed no data slots: $line"
    stored_read=$(reassemble "$S0" "$S1" "$S2" "$S3")
    cap_read=$(reassemble "$C0" "$C1" "$C2" "$C3")
    echo "  creative readout: stored=$stored_read capacity=$cap_read limbs=($S0 $S1 $S2 $S3 | $C0 $C1 $C2 $C3)"
    [ "$S3" = 32767 ] && [ "$C3" = 32767 ] \
        || fail "the creative top limb is not 0x7FFF: stored ($S0 $S1 $S2 $S3), capacity ($C0 $C1 $C2 $C3)"
    [ "$stored_read" = "$CREATIVE_EXTREME" ] \
        || fail "the creative stored limbs reassemble to $stored_read, not $CREATIVE_EXTREME"
    [ "$cap_read" = "$CREATIVE_EXTREME" ] \
        || fail "the creative capacity limbs reassemble to $cap_read, not $CREATIVE_EXTREME"
    case "$line" in
        *"stored ∞/∞"*) ;;
        *) fail "the creative readout does not print stored ∞/∞: $line" ;;
    esac
    gui=$(ctl ui | jq -r '"\(.gui_size[0]) \(.gui_size[1])"')
    shotdir=${SHOT_DIR:-$SCRATCH}
    mkdir -p "$shotdir"
    shot=$shotdir/bar-creative.png
    ctl screenshot "$shot" >/dev/null || fail "no screenshot of the creative menu"
    read -r filled trough <<<"$(python3 "$PORT/tools/bar_check.py" "$shot" $gui)" \
        || fail "the creative screenshot could not be read"
    echo "  bar at $stored_read/$cap_read: $filled of 70 GUI px filled, $trough dark"
    awk -v f="$filled" 'BEGIN { exit !(f >= 60) }' \
        || fail "the bar is not full for $stored_read/$cap_read: $filled px"
    awk -v d="$trough" 'BEGIN { exit !(d <= 15) }' \
        || fail "the bar is not full for $stored_read/$cap_read: $trough trough px left"
    if [ "$MENU_EXTREME_NEGATIVE" = 1 ]; then
        echo "(selftest: must fail) menu-extreme-negative: asserting the creative stored top limb is 32766"
        [ "$S3" = 32766 ] \
            || fail "MENU_EXTREME_NEGATIVE: the creative stored top limb reads $S3 (0x7FFF), so the assertion is alive"
        echo "MENU_EXTREME_NEGATIVE unexpectedly matched the top limb"
        exit 0
    fi
    ctl close >/dev/null
    ctl wait 6

    # The infinite disk: an unbounded capacity (the same sentinel limbs, printed
    # ∞) and an amount that grows on insert. Nothing on this network is a storage
    # block, so the usage is 0 and the 5000 deposit stays put.
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run setblock 44 64 4 refinedstorage:controller"
    ctl command "execute in minecraft:the_end run setblock 45 64 4 refinedstorage:cable"
    ctl command "execute in minecraft:the_end run setblock 46 64 4 refinedstorage:disk_drive"
    ctl command "execute in minecraft:the_end run setblock 47 64 4 refinedtypes:network_energizer"
    ctl wait 16
    expect_info 47 64 4 "online (0 storage, 1 energizer, 1 controller, 1 drive, 0 grid)"
    ctl give refinedtypes:infinite_energy_storage_disk 1 >/dev/null
    ctl wait 4
    ctl command "execute in minecraft:the_end run tp @s 46.5 64 6.5" >/dev/null
    ctl wait 4
    disk_into_drive refinedtypes:infinite_energy_storage_disk 46 64 4 \
        || fail "the infinite disk stayed in the hand after the drive click"
    reply=$(deposit 47 64 4 energy 5000)
    echo "  infinite deposit: $reply"
    case "$reply" in
        "Deposited 5000 energy"*) ;;
        *) fail "the infinite disk did not take the 5000: $reply" ;;
    esac
    open_menu 47 64 4 "the infinite-store energizer's menu"
    line=$(menu 47 64 4)
    echo "  menu (infinite): $line"
    menu_limbs "$line" || fail "/refinedtypes menu printed no data slots: $line"
    stored_read=$(reassemble "$S0" "$S1" "$S2" "$S3")
    cap_read=$(reassemble "$C0" "$C1" "$C2" "$C3")
    echo "  infinite readout: stored=$stored_read capacity=$cap_read limbs=($S0 $S1 $S2 $S3 | $C0 $C1 $C2 $C3)"
    [ "$C3" = 32767 ] \
        || fail "the infinite capacity's top limb is not 0x7FFF: ($C0 $C1 $C2 $C3)"
    [ "$cap_read" = "$CREATIVE_EXTREME" ] \
        || fail "the infinite capacity limbs reassemble to $cap_read, not $CREATIVE_EXTREME"
    case "$line" in
        *"/∞"*) ;;
        *) fail "the infinite readout does not print an ∞ capacity: $line" ;;
    esac
    [ "$stored_read" -le 5000 ] && [ "$stored_read" -ge 4900 ] \
        || fail "the infinite store does not hold the deposited 5000: $stored_read ($line)"
    live=$(stored 47 64 4 energy)
    echo "  info just after the infinite readout: $live"
    [ -n "$live" ] || fail "the info line has no energy amount: $(info 47 64 4)"
    [ $((live - stored_read)) -le 100 ] && [ $((stored_read - live)) -le 100 ] \
        || fail "the menu reads $stored_read while the network reads $live"
    shot=$shotdir/bar-infinite.png
    ctl screenshot "$shot" >/dev/null || fail "no screenshot of the infinite menu"
    read -r filled trough <<<"$(python3 "$PORT/tools/bar_check.py" "$shot" $gui)" \
        || fail "the infinite screenshot could not be read"
    echo "  bar at $stored_read/$cap_read: $filled of 70 GUI px filled, $trough dark"
    awk -v f="$filled" 'BEGIN { exit !(f >= 60) }' \
        || fail "the bar is not full for $stored_read/$cap_read: $filled px"
    ctl close >/dev/null
    ctl wait 6
    ctl command "clear @s" >/dev/null
}

# --- slice 19 (top-up): the menu readout on an offline network ---------------
# The `capacity == 0` branch of the bar. A controller break leaves the network
# offline, and upstream's node is inactive without it, so both menu getters
# answer 0: eight zero limbs, `stored 0/0`, and an empty bar over its full
# trough. The energizer's 1000 FE buffer is deliberately left charged - it is a
# kick-start for an online network, not a readout on a dead one - and the online
# read of the same network is the differential.
menu_offline_section() {
    echo "== slice 19 (top-up): the Network Energizer's menu readout on an offline network =="
    local line stored_read cap_read shotdir shot gui filled trough
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null

    ctl command "execute in minecraft:the_end run setblock 36 64 6 refinedstorage:controller"
    ctl command "execute in minecraft:the_end run setblock 37 64 6 refinedstorage:cable"
    ctl command "execute in minecraft:the_end run setblock 38 64 6 refinedtypes:64k_energy_storage_block"
    ctl command "execute in minecraft:the_end run setblock 39 64 6 refinedtypes:network_energizer"
    ctl wait 16
    expect_info 39 64 6 "online (1 storage, 1 energizer, 1 controller, 0 drive, 0 grid)"

    # The online read first: an empty 64k block and the full 1000 FE buffer read
    # 1,000/64,000 (the buffer is the readout while the network holds nothing).
    open_menu 39 64 6 "the energizer's menu"
    line=$(menu 39 64 6)
    echo "  menu (online): $line"
    menu_limbs "$line" || fail "/refinedtypes menu printed no data slots: $line"
    stored_read=$(reassemble "$S0" "$S1" "$S2" "$S3")
    cap_read=$(reassemble "$C0" "$C1" "$C2" "$C3")
    echo "  online readout: stored=$stored_read capacity=$cap_read limbs=($S0 $S1 $S2 $S3 | $C0 $C1 $C2 $C3)"
    [ "$cap_read" = 64000 ] || fail "the online capacity is not the 64k tier's: $cap_read ($line)"
    [ "$stored_read" -ge 1 ] && [ "$stored_read" -le 1000 ] \
        || fail "the online readout does not fall back to the energizer's buffer: $stored_read ($line)"
    ctl close >/dev/null
    ctl wait 6

    # Break the controller: the network is offline from here on.
    ctl command "gamemode survival @s" >/dev/null
    undying
    ctl give minecraft:diamond_pickaxe 1 >/dev/null
    ctl wait 4
    ctl select minecraft:diamond_pickaxe >/dev/null
    ctl command "execute in minecraft:the_end run tp @s 36.5 64 6.5" >/dev/null
    ctl wait 6
    ctl break 36 64 6
    ctl wait 12
    ctl command "clear @s refinedstorage:controller" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl wait 4
    expect_info 39 64 6 "offline"

    open_menu 39 64 6 "the offline energizer's menu"
    line=$(menu 39 64 6)
    echo "  menu (offline): $line"
    menu_limbs "$line" || fail "/refinedtypes menu printed no data slots: $line"
    stored_read=$(reassemble "$S0" "$S1" "$S2" "$S3")
    cap_read=$(reassemble "$C0" "$C1" "$C2" "$C3")
    echo "  offline readout: stored=$stored_read capacity=$cap_read limbs=($S0 $S1 $S2 $S3 | $C0 $C1 $C2 $C3)"
    [ "$S0$S1$S2$S3$C0$C1$C2$C3" = "00000000" ] \
        || fail "an offline network's menu limbs are not all zero: ($S0 $S1 $S2 $S3 | $C0 $C1 $C2 $C3)"
    case "$line" in
        *"stored 0/0"*) ;;
        *) fail "the offline readout does not print stored 0/0: $line" ;;
    esac
    gui=$(ctl ui | jq -r '"\(.gui_size[0]) \(.gui_size[1])"')
    shotdir=${SHOT_DIR:-$SCRATCH}
    mkdir -p "$shotdir"
    shot=$shotdir/bar-offline.png
    ctl screenshot "$shot" >/dev/null || fail "no screenshot of the offline menu"
    read -r filled trough <<<"$(python3 "$PORT/tools/bar_check.py" "$shot" $gui)" \
        || fail "the offline screenshot could not be read"
    echo "  bar at $stored_read/$cap_read: $filled of 70 GUI px filled, $trough dark (the full trough)"
    awk -v f="$filled" 'BEGIN { exit !(f <= 4) }' \
        || fail "the bar is not empty for an offline network: $filled px"
    awk -v d="$trough" 'BEGIN { exit !(d >= 60) }' \
        || fail "the bar's trough is not drawn for an offline network: $trough px"
    if [ "$MENU_OFFLINE_NEGATIVE" = 1 ]; then
        echo "(selftest: must fail) menu-offline-negative: asserting the offline capacity is still the tier's 64000"
        [ "$cap_read" = 64000 ] \
            || fail "MENU_OFFLINE_NEGATIVE: the offline capacity reads $cap_read (all limbs zero), so the assertion is alive"
        echo "MENU_OFFLINE_NEGATIVE unexpectedly read the online capacity"
        exit 0
    fi
    ctl close >/dev/null
    ctl wait 6
}

# --- slice 20 (top-up): the energizer's active state across an offline break -----
# The `active` block property is the network's state: the block shows active only
# while a controller is on the network and the tick covered the usage. The
# energizer's payload keeps the last tick's covered flag, which stays true offline
# because an offline network has nothing to spend - so offline the block reads
# `active=false` while `/refinedtypes info` reads the payload's `active`. On
# restoring the controller both must be active again: the property is read from the
# block and written when it disagrees, not remembered from the payload (a payload
# that still says active used to keep the block false after the restore).
# `ENERGIZER_STATE_ONLY=1` focuses the leg; `ENERGIZER_STATE_NEGATIVE=1` inverts the
# restored assertion and must FAIL (the hosted SELFTEST leg reaches it via
# `-f selftest_name=energizer-state`).
energizer_state_section() {
    echo "== slice 20 (top-up): the Network Energizer's active state across an offline break and restore =="
    local line
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null

    # The slice-19 network: controller 36, cable 37, 64k energy block 38, energizer 39.
    ctl command "execute in minecraft:the_end run setblock 36 64 6 refinedstorage:controller"
    ctl command "execute in minecraft:the_end run setblock 37 64 6 refinedstorage:cable"
    ctl command "execute in minecraft:the_end run setblock 38 64 6 refinedtypes:64k_energy_storage_block"
    ctl command "execute in minecraft:the_end run setblock 39 64 6 refinedtypes:network_energizer"
    ctl wait 16
    expect_state 39 64 6 'refinedtypes:network_energizer[active=true]'
    expect_info 39 64 6 "online (1 storage, 1 energizer, 1 controller, 0 drive, 0 grid)"
    line=$(info 39 64 6)
    echo "  info (online): $line"
    case "$line" in
        *" active") ;;
        *) fail "the online energizer info does not read active: $line" ;;
    esac

    # Break the controller: the network is offline, the block property is forced
    # false, and the payload keeps active (the last tick covered an empty usage).
    ctl command "gamemode survival @s" >/dev/null
    undying
    ctl give minecraft:diamond_pickaxe 1 >/dev/null
    ctl wait 4
    ctl select minecraft:diamond_pickaxe >/dev/null
    ctl command "execute in minecraft:the_end run tp @s 36.5 64 6.5" >/dev/null
    ctl wait 6
    ctl break 36 64 6
    ctl wait 12
    ctl command "clear @s refinedstorage:controller" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl wait 4
    expect_info 39 64 6 "offline"
    expect_state 39 64 6 'refinedtypes:network_energizer[active=false]'
    line=$(info 39 64 6)
    echo "  info (offline): $line"
    case "$line" in
        *" active") ;;
        *) fail "the offline payload does not keep the last tick's active: $line" ;;
    esac

    # Restore the controller: the block must be active again, and the payload too.
    ctl command "execute in minecraft:the_end run setblock 36 64 6 refinedstorage:controller" >/dev/null
    ctl wait 16
    expect_info 39 64 6 "online"
    expect_state 39 64 6 'refinedtypes:network_energizer[active=true]'
    line=$(info 39 64 6)
    echo "  info (restored): $line"
    case "$line" in
        *" active") ;;
        *) fail "the restored energizer info does not read active: $line" ;;
    esac

    if [ "$ENERGIZER_STATE_NEGATIVE" = 1 ]; then
        echo "(selftest: must fail) energizer-state-negative: asserting the restored block is still inactive"
        [ "$(block 39 64 6)" = 'refinedtypes:network_energizer[active=false]' ] \
            || fail "ENERGIZER_STATE_NEGATIVE: the restored block reads $(block 39 64 6), so the assertion is alive"
        echo "ENERGIZER_STATE_NEGATIVE unexpectedly matched the restored state"
        exit 0
    fi
}

# --- slice 21 (top-up): the menu's readout after the controller returns ------
# The differential slice 19 left open: its offline leg ends on `stored 0/0`, and
# the same network's menu once the controller is restored had never been read in
# game. With the 64k block empty the restored read must be the reverse of the
# offline eight zeros: the capacity is the tier's 64,000 and the stored amount is
# the energizer's buffer fallback (1..1000). `MENU_RESTORED_ONLY=1` focuses the
# leg; `MENU_RESTORED_NEGATIVE=1` inverts the capacity assertion and must FAIL
# (the hosted SELFTEST leg reaches it via `-f selftest_name=menu-restored`).
menu_restored_section() {
    echo "== slice 21 (top-up): the Network Energizer's menu readout after the controller returns =="
    local line stored_read cap_read shotdir shot gui filled trough
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null

    # The slice-20 network: controller 36, cable 37, 64k energy block 38, energizer 39.
    ctl command "execute in minecraft:the_end run setblock 36 64 6 refinedstorage:controller"
    ctl command "execute in minecraft:the_end run setblock 37 64 6 refinedstorage:cable"
    ctl command "execute in minecraft:the_end run setblock 38 64 6 refinedtypes:64k_energy_storage_block"
    ctl command "execute in minecraft:the_end run setblock 39 64 6 refinedtypes:network_energizer"
    ctl wait 16
    expect_info 39 64 6 "online (1 storage, 1 energizer, 1 controller, 0 drive, 0 grid)"

    # Break the controller: the network is offline from here on.
    ctl command "gamemode survival @s" >/dev/null
    undying
    ctl give minecraft:diamond_pickaxe 1 >/dev/null
    ctl wait 4
    ctl select minecraft:diamond_pickaxe >/dev/null
    ctl command "execute in minecraft:the_end run tp @s 36.5 64 6.5" >/dev/null
    ctl wait 6
    ctl break 36 64 6
    ctl wait 12
    ctl command "clear @s refinedstorage:controller" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl wait 4
    expect_info 39 64 6 "offline"

    # The offline read: eight zero limbs, as slice 19 proved.
    open_menu 39 64 6 "the offline energizer's menu"
    line=$(menu 39 64 6)
    echo "  menu (offline): $line"
    menu_limbs "$line" || fail "/refinedtypes menu printed no data slots: $line"
    [ "$S0$S1$S2$S3$C0$C1$C2$C3" = "00000000" ] \
        || fail "an offline network's menu limbs are not all zero: ($S0 $S1 $S2 $S3 | $C0 $C1 $C2 $C3)"
    ctl close >/dev/null
    ctl wait 6

    # Restore the controller: the network is online again, the 64k block still
    # empty, the buffer charged.
    ctl command "execute in minecraft:the_end run setblock 36 64 6 refinedstorage:controller" >/dev/null
    ctl wait 16
    expect_info 39 64 6 "online"

    # The restored read: the reverse of the offline eight zeros.
    open_menu 39 64 6 "the restored energizer's menu"
    line=$(menu 39 64 6)
    echo "  menu (restored): $line"
    menu_limbs "$line" || fail "/refinedtypes menu printed no data slots: $line"
    stored_read=$(reassemble "$S0" "$S1" "$S2" "$S3")
    cap_read=$(reassemble "$C0" "$C1" "$C2" "$C3")
    echo "  restored readout: stored=$stored_read capacity=$cap_read limbs=($S0 $S1 $S2 $S3 | $C0 $C1 $C2 $C3)"
    [ "$cap_read" = 64000 ] \
        || fail "the restored capacity is not the 64k tier's: $cap_read ($line)"
    [ "$stored_read" -ge 1 ] && [ "$stored_read" -le 1000 ] \
        || fail "the restored readout does not fall back to the energizer's buffer: $stored_read ($line)"
    gui=$(ctl ui | jq -r '"\(.gui_size[0]) \(.gui_size[1])"')
    shotdir=${SHOT_DIR:-$SCRATCH}
    mkdir -p "$shotdir"
    if [ "$MENU_RESTORED_NEGATIVE" = 1 ]; then
        shot=$shotdir/bar-restored-negative.png
    else
        shot=$shotdir/bar-restored.png
    fi
    ctl screenshot "$shot" >/dev/null || fail "no screenshot of the restored menu"
    read -r filled trough <<<"$(python3 "$PORT/tools/bar_check.py" "$shot" $gui)" \
        || fail "the restored screenshot could not be read"
    echo "  bar at $stored_read/$cap_read: $filled of 70 GUI px filled, $trough dark"
    [ -n "$filled" ] && [ -n "$trough" ] || fail "the restored bar measurement is empty"
    awk -v f="$filled" 'BEGIN { exit !(f <= 4) }' \
        || fail "the bar is not a sliver for the buffer against the 64k tier: $filled px"
    awk -v d="$trough" 'BEGIN { exit !(d >= 60) }' \
        || fail "the bar's trough is not drawn for the restored network: $trough px"
    if [ "$MENU_RESTORED_NEGATIVE" = 1 ]; then
        echo "(selftest: must fail) menu-restored-negative: asserting the restored capacity is not the tier's 64000"
        [ "$cap_read" != 64000 ] \
            || fail "MENU_RESTORED_NEGATIVE: the restored capacity reads $cap_read (the tier's), so the assertion is alive"
        echo "MENU_RESTORED_NEGATIVE unexpectedly read a capacity other than the tier's"
        exit 0
    fi
    ctl close >/dev/null
    ctl wait 6
}

# --- slice 22 (top-up): the restored menu over a charged 64k block -----------
# Slice 21 proved the buffer fallback (energy.stored == 0) after the controller
# returned; the `energy.stored > 0` branch of the readout has never been read
# through the menu in game. The 64k block is charged to 5,000 before the break,
# so after the restore the eight limbs must reassemble the block's own amount
# (4,300..5,000: the 5,000 minus the 2 FE/t the network pays over the elapsed
# ticks) and a capacity of exactly 64,000. `MENU_RESTORED_CHARGED_ONLY=1`
# focuses the leg; `MENU_RESTORED_CHARGED_NEGATIVE=1` inverts the stored
# assertion and must FAIL (the hosted SELFTEST leg reaches it via
# `-f selftest_name=menu-restored-charged`).
menu_restored_charged_section() {
    echo "== slice 22 (top-up): the Network Energizer's menu readout after the controller returns, over a charged 64k block =="
    local line stored_read cap_read reply block_amount shotdir shot gui filled trough
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null

    # The slice-21 network, cleared first: a setblock onto the identical block
    # keeps the old block entity (and its amount), so every cell starts as air.
    ctl command "execute in minecraft:the_end run fill 36 64 6 39 64 6 minecraft:air"
    ctl command "execute in minecraft:the_end run setblock 36 64 6 refinedstorage:controller"
    ctl command "execute in minecraft:the_end run setblock 37 64 6 refinedstorage:cable"
    ctl command "execute in minecraft:the_end run setblock 38 64 6 refinedtypes:64k_energy_storage_block"
    ctl command "execute in minecraft:the_end run setblock 39 64 6 refinedtypes:network_energizer"
    ctl wait 16
    expect_info 39 64 6 "online (1 storage, 1 energizer, 1 controller, 0 drive, 0 grid)"
    expect_info 39 64 6 "energy 0/64000"

    # Charge the block before breaking anything: the network's only energy
    # storage holds the 5,000, so the restored read has an amount to carry.
    reply=$(deposit 39 64 6 energy 5000)
    echo "  deposit: $reply"
    case "$reply" in
        *"Deposited 5000 energy"*) ;;
        *) fail "the 64k block did not take the 5000: $reply" ;;
    esac
    case "$reply" in
        *"5000/64000"*) ;;
        *) fail "the network does not report the 5000 in its 64k block: $reply" ;;
    esac
    block_amount=$(ctl command "data get block 38 64 6 Amount" | jq -r '.chat[0] // empty' | blockdrain_amount)
    echo "  block after the deposit: Amount=$block_amount"
    [ -n "$block_amount" ] && [ "$block_amount" -ge 4900 ] \
        || fail "the 64k block's saved Amount is not the deposited 5000: $block_amount"

    # Break the controller with the pickaxe (survival), then restore it.
    ctl command "gamemode survival @s" >/dev/null
    undying
    ctl give minecraft:diamond_pickaxe 1 >/dev/null
    ctl wait 4
    ctl select minecraft:diamond_pickaxe >/dev/null
    ctl command "execute in minecraft:the_end run tp @s 36.5 64 6.5" >/dev/null
    ctl wait 6
    ctl break 36 64 6
    ctl wait 12
    ctl command "clear @s refinedstorage:controller" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl wait 4
    expect_info 39 64 6 "offline"
    ctl command "execute in minecraft:the_end run setblock 36 64 6 refinedstorage:controller" >/dev/null
    ctl wait 16
    expect_info 39 64 6 "online"

    # The restored read over the charged block: the stored limbs are the
    # block's own amount, the capacity limbs the tier's 64,000.
    open_menu 39 64 6 "the restored energizer's menu"
    line=$(menu 39 64 6)
    echo "  menu (restored, charged): $line"
    menu_limbs "$line" || fail "/refinedtypes menu printed no data slots: $line"
    stored_read=$(reassemble "$S0" "$S1" "$S2" "$S3")
    cap_read=$(reassemble "$C0" "$C1" "$C2" "$C3")
    echo "  restored charged readout: stored=$stored_read capacity=$cap_read limbs=($S0 $S1 $S2 $S3 | $C0 $C1 $C2 $C3)"
    [ "$cap_read" = 64000 ] \
        || fail "the restored capacity over a charged block is not the 64k tier's: $cap_read ($line)"
    [ "$stored_read" -ge 4300 ] && [ "$stored_read" -le 5000 ] \
        || fail "the restored readout over a charged block is not the block's own amount (4300..5000): $stored_read ($line)"

    # The cross-check: the menu's stored limbs are the block's own saved Amount,
    # read a tick or two later through a different accessor.
    block_amount=$(ctl command "data get block 38 64 6 Amount" | jq -r '.chat[0] // empty' | blockdrain_amount)
    echo "  block at the readout: Amount=$block_amount"
    [ -n "$block_amount" ] && [ "$block_amount" -ge 4300 ] \
        || fail "the 64k block no longer holds the charged amount: $block_amount"
    [ "$block_amount" -le "$stored_read" ] && [ $((stored_read - block_amount)) -le 100 ] \
        || fail "the menu reads $stored_read while the block holds $block_amount: the limbs are not the block's amount"

    gui=$(ctl ui | jq -r '"\(.gui_size[0]) \(.gui_size[1])"')
    shotdir=${SHOT_DIR:-$SCRATCH}
    mkdir -p "$shotdir"
    if [ "$MENU_RESTORED_CHARGED_NEGATIVE" = 1 ]; then
        shot=$shotdir/bar-restored-charged-negative.png
    else
        shot=$shotdir/bar-restored-charged.png
    fi
    ctl screenshot "$shot" >/dev/null || fail "no screenshot of the restored charged menu"
    read -r filled trough <<<"$(python3 "$PORT/tools/bar_check.py" "$shot" $gui)" \
        || fail "the restored charged screenshot could not be read"
    echo "  bar at $stored_read/$cap_read: $filled of 70 GUI px filled, $trough dark"
    awk -v f="$filled" 'BEGIN { exit !(f >= 1 && f <= 12) }' \
        || fail "the bar is not a small gauge for $stored_read/$cap_read: $filled px"
    awk -v d="$trough" 'BEGIN { exit !(d >= 55) }' \
        || fail "the bar's trough is not drawn for the restored charged network: $trough px"
    if [ "$MENU_RESTORED_CHARGED_NEGATIVE" = 1 ]; then
        echo "(selftest: must fail) menu-restored-charged-negative: asserting the restored stored amount is outside 4300..5000"
        if [ "$stored_read" -ge 4300 ] && [ "$stored_read" -le 5000 ]; then
            fail "MENU_RESTORED_CHARGED_NEGATIVE: the restored stored reads $stored_read (in 4300..5000), so the assertion is alive"
        fi
        echo "MENU_RESTORED_CHARGED_NEGATIVE unexpectedly read outside the range"
        exit 0
    fi
    ctl close >/dev/null
    ctl wait 6
}

# --- slice 23 (top-up): the readout's branch boundary -----------------------
# A charged block drained to empty while the menu is open: the `energy.stored
# > 0` branch (slice 22) and the buffer fallback (slice 21) were each proved,
# but the exact transition has never been read in one continuous run. Only 60
# FE is inserted (30 ticks at the 2 FE/t usage), the menu is read while it is
# charged, then `ctl wait 60` empties the block and the menu is read again:
# the saved Amount is 0 and the stored limbs are the energizer's buffer, still
# against the 64k tier's capacity. `MENU_BOUNDARY_ONLY=1` focuses the leg;
# `MENU_BOUNDARY_NEGATIVE=1` inverts the post-drain assertion and must FAIL
# (the hosted SELFTEST leg reaches it via `-f selftest_name=menu-boundary`).
menu_boundary_section() {
    echo "== slice 23 (top-up): the Network Energizer's menu readout across a charged-to-empty boundary =="
    local line stored_read cap_read reply block_amount shotdir shot gui filled trough info_line buffer_now pre_stored
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null

    # The slice-22 network, cleared first: a setblock onto the identical block
    # keeps the old block entity (and its amount).
    ctl command "execute in minecraft:the_end run fill 36 64 6 39 64 6 minecraft:air"
    ctl command "execute in minecraft:the_end run setblock 36 64 6 refinedstorage:controller"
    ctl command "execute in minecraft:the_end run setblock 37 64 6 refinedstorage:cable"
    ctl command "execute in minecraft:the_end run setblock 38 64 6 refinedtypes:64k_energy_storage_block"
    ctl command "execute in minecraft:the_end run setblock 39 64 6 refinedtypes:network_energizer"
    ctl wait 16
    expect_info 39 64 6 "online (1 storage, 1 energizer, 1 controller, 0 drive, 0 grid)"
    expect_info 39 64 6 "energy 0/64000"

    # Open the menu first: the insert is then the only act between it and the
    # first read, so the 60 FE cannot drain unseen (30 ticks at 2 FE/t).
    open_menu 39 64 6 "the energizer's menu"

    reply=$(deposit 39 64 6 energy 60)
    echo "  insert: $reply"
    case "$reply" in
        *"Deposited 60 energy"*) ;;
        *) fail "the 64k block did not take the 60: $reply" ;;
    esac

    # The charged side: the stored limbs are the block's own small amount, not
    # the ~1000 FE buffer, and the capacity is the tier's.
    line=$(menu 39 64 6)
    echo "  menu (charged): $line"
    menu_limbs "$line" || fail "/refinedtypes menu printed no data slots: $line"
    stored_read=$(reassemble "$S0" "$S1" "$S2" "$S3")
    cap_read=$(reassemble "$C0" "$C1" "$C2" "$C3")
    pre_stored=$stored_read
    echo "  charged readout: stored=$stored_read capacity=$cap_read limbs=($S0 $S1 $S2 $S3 | $C0 $C1 $C2 $C3)"
    [ "$cap_read" = 64000 ] \
        || fail "the charged capacity is not the 64k tier's: $cap_read ($line)"
    [ "$stored_read" -gt 0 ] && [ "$stored_read" -le 60 ] \
        || fail "the charged readout is not the inserted 1..60 (the buffer would be ~1000): $stored_read ($line)"
    block_amount=$(ctl command "data get block 38 64 6 Amount" | jq -r '.chat[0] // empty' | blockdrain_amount)
    echo "  block at the charged read: Amount=$block_amount"
    [ -n "$block_amount" ] && [ "$block_amount" -le "$stored_read" ] \
        && [ $((stored_read - block_amount)) -le 100 ] \
        || fail "the menu reads $stored_read while the block holds $block_amount: the limbs are not the block's amount"

    gui=$(ctl ui | jq -r '"\(.gui_size[0]) \(.gui_size[1])"')
    shotdir=${SHOT_DIR:-$SCRATCH}
    mkdir -p "$shotdir"
    if [ "$MENU_BOUNDARY_NEGATIVE" = 1 ]; then
        shot=$shotdir/bar-boundary-charged-negative.png
    else
        shot=$shotdir/bar-boundary-charged.png
    fi
    ctl screenshot "$shot" >/dev/null || fail "no screenshot of the charged boundary menu"
    read -r filled trough <<<"$(python3 "$PORT/tools/bar_check.py" "$shot" $gui)" \
        || fail "the charged boundary screenshot could not be read"
    echo "  bar at $stored_read/$cap_read: $filled of 70 GUI px filled, $trough dark"
    awk -v f="$filled" 'BEGIN { exit !(f <= 1) }' \
        || fail "the bar is not (nearly) empty for the 60 against the 64k tier: $filled px"
    awk -v d="$trough" 'BEGIN { exit !(d >= 55) }' \
        || fail "the bar's trough is not drawn for the charged boundary network: $trough px"

    # The drain: 60 FE at 2 FE/t empties the block; the buffer then covers.
    ctl wait 60
    block_amount=$(ctl command "data get block 38 64 6 Amount" | jq -r '.chat[0] // empty' | blockdrain_amount)
    echo "  block after the drain: Amount=$block_amount"
    [ "$block_amount" = 0 ] \
        || fail "the 64k block did not drain to 0 in 60 ticks: $block_amount"
    expect_info 39 64 6 "energy 0/64000"

    # The empty side: the readout crosses to the buffer in the same run.
    line=$(menu 39 64 6)
    echo "  menu (drained): $line"
    menu_limbs "$line" || fail "/refinedtypes menu printed no data slots: $line"
    stored_read=$(reassemble "$S0" "$S1" "$S2" "$S3")
    cap_read=$(reassemble "$C0" "$C1" "$C2" "$C3")
    echo "  drained readout: stored=$stored_read capacity=$cap_read limbs=($S0 $S1 $S2 $S3 | $C0 $C1 $C2 $C3)"
    [ "$cap_read" = 64000 ] \
        || fail "the drained capacity is not the 64k tier's: $cap_read ($line)"
    [ "$stored_read" -gt 60 ] && [ "$stored_read" -le 1000 ] \
        || fail "the drained readout is not the energizer's buffer (>60, <=1000): $stored_read ($line; charged read was $pre_stored)"
    info_line=$(info 39 64 6)
    echo "  info at the drained read: $info_line"
    buffer_now=$(sed -n 's/.*energizer \([0-9]*\)\/1000.*/\1/p' <<<"$info_line" | head -1)
    [ -n "$buffer_now" ] || fail "the info line does not report the energizer's buffer: $info_line"
    awk -v a="$stored_read" -v b="$buffer_now" 'BEGIN { d = a - b; if (d < 0) d = -d; exit !(d <= 40) }' \
        || fail "the menu reads $stored_read while the energizer's buffer is $buffer_now: the limbs are not the buffer"

    if [ "$MENU_BOUNDARY_NEGATIVE" = 1 ]; then
        shot=$shotdir/bar-boundary-drained-negative.png
    else
        shot=$shotdir/bar-boundary-drained.png
    fi
    ctl screenshot "$shot" >/dev/null || fail "no screenshot of the drained boundary menu"
    read -r filled trough <<<"$(python3 "$PORT/tools/bar_check.py" "$shot" $gui)" \
        || fail "the drained boundary screenshot could not be read"
    echo "  bar at $stored_read/$cap_read: $filled of 70 GUI px filled, $trough dark"
    awk -v f="$filled" 'BEGIN { exit !(f <= 3) }' \
        || fail "the bar is not small for the buffer against the 64k tier: $filled px"
    awk -v d="$trough" 'BEGIN { exit !(d >= 55) }' \
        || fail "the bar's trough is not drawn for the drained boundary network: $trough px"

    if [ "$MENU_BOUNDARY_NEGATIVE" = 1 ]; then
        echo "(selftest: must fail) menu-boundary-negative: asserting the post-drain stored is still the block's (<= 60)"
        [ "$stored_read" -le 60 ] \
            || fail "MENU_BOUNDARY_NEGATIVE: the post-drain stored reads $stored_read (the buffer), so the assertion that it is still the block's is alive"
        echo "MENU_BOUNDARY_NEGATIVE unexpectedly read the block's amount after the drain"
        exit 0
    fi
    ctl close >/dev/null
    ctl wait 6
}

# --- slice 24 (top-up): the gauge's midpoint ---------------------------------
# Every in-game bar read so far is a boundary (empty, sliver, full); the middle
# of `bar_fraction` has only the unit test
# `the_energizer_bar_is_empty_half_and_full`. A 64k block charged to 32,000 is
# exactly half: the eight limbs must reassemble 31,900..32,000 over the 64k
# capacity, and the screenshot's 16x70 gauge must measure ~35 filled with ~35
# trough. `MENU_HALF_ONLY=1` focuses the leg; `MENU_HALF_NEGATIVE=1` asserts the
# bar reads empty and must FAIL (the hosted SELFTEST leg reaches it via
# `-f selftest_name=menu-half`).
menu_half_section() {
    echo "== slice 24 (top-up): the Network Energizer's menu gauge at half charge =="
    local line stored_read cap_read reply shotdir shot gui filled trough
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null

    # A fresh network on its own row (z=10): a setblock onto an identical block
    # keeps the old block entity and its amount.
    ctl command "execute in minecraft:the_end run fill 36 64 10 39 64 10 minecraft:air"
    ctl command "execute in minecraft:the_end run setblock 36 64 10 refinedstorage:controller"
    ctl command "execute in minecraft:the_end run setblock 37 64 10 refinedstorage:cable"
    ctl command "execute in minecraft:the_end run setblock 38 64 10 refinedtypes:64k_energy_storage_block"
    ctl command "execute in minecraft:the_end run setblock 39 64 10 refinedtypes:network_energizer"
    ctl wait 16
    expect_info 39 64 10 "online (1 storage, 1 energizer, 1 controller, 0 drive, 0 grid)"
    expect_info 39 64 10 "energy 0/64000"

    reply=$(deposit 39 64 10 energy 32000)
    echo "  insert: $reply"
    case "$reply" in
        *"Deposited 32000 energy"*) ;;
        *) fail "the 64k block did not take the 32000: $reply" ;;
    esac

    open_menu 39 64 10 "the energizer's menu"

    # The readout: the block's own amount (the 2 FE/t drains a little between
    # the insert and this read) over the 64k tier's capacity.
    line=$(menu 39 64 10)
    echo "  menu (half): $line"
    menu_limbs "$line" || fail "/refinedtypes menu printed no data slots: $line"
    stored_read=$(reassemble "$S0" "$S1" "$S2" "$S3")
    cap_read=$(reassemble "$C0" "$C1" "$C2" "$C3")
    echo "  half readout: stored=$stored_read capacity=$cap_read limbs=($S0 $S1 $S2 $S3 | $C0 $C1 $C2 $C3)"
    [ "$cap_read" = 64000 ] \
        || fail "the half-charged capacity is not the 64k tier's: $cap_read ($line)"
    [ "$stored_read" -ge 31900 ] && [ "$stored_read" -le 32000 ] \
        || fail "the half-charged readout is not the deposited 32000 (31900..32000, the 2 FE/t in between): $stored_read ($line)"

    # The gauge: half of the 16x70 bar is the green fill, the other half the
    # trough (the fill is drawn bottom-up, so half reads ~35 filled, ~35 dark).
    gui=$(ctl ui | jq -r '"\(.gui_size[0]) \(.gui_size[1])"')
    shotdir=${SHOT_DIR:-$SCRATCH}
    mkdir -p "$shotdir"
    if [ "$MENU_HALF_NEGATIVE" = 1 ]; then
        shot=$shotdir/bar-half-negative.png
    else
        shot=$shotdir/bar-half.png
    fi
    ctl screenshot "$shot" >/dev/null || fail "no screenshot of the half-charged menu"
    read -r filled trough <<<"$(python3 "$PORT/tools/bar_check.py" "$shot" $gui)" \
        || fail "the half-charged screenshot could not be read"
    echo "  bar at $stored_read/$cap_read: $filled of 70 GUI px filled, $trough dark"

    if [ "$MENU_HALF_NEGATIVE" = 1 ]; then
        echo "(selftest: must fail) menu-half-negative: asserting the bar reads empty at half charge"
        awk -v f="$filled" 'BEGIN { exit !(f <= 2) }' \
            || fail "MENU_HALF_NEGATIVE: the bar reads $filled of 70 px for a half-charged block, so the assertion is alive"
        echo "MENU_HALF_NEGATIVE unexpectedly read an empty bar"
        exit 0
    fi

    awk -v f="$filled" 'BEGIN { exit !(f >= 33 && f <= 37) }' \
        || fail "the bar is not half full for $stored_read/$cap_read: $filled px"
    awk -v d="$trough" 'BEGIN { exit !(d >= 33 && d <= 37) }' \
        || fail "the bar's trough is not the other half for $stored_read/$cap_read: $trough dark px"
    ctl close >/dev/null
    ctl wait 6
}

# The 27 storage parts through the parent's recipe chain: each part id is consumed by
# one carried recipe (its shapeless disk recipe: the parent's storage housing plus this
# exact part), crafted in game with the declared output and count, the part consumed,
# and the part's own cell replaced by a non-ingredient as the control. The ids are
# enumerated from the package's recipes by the driver, never listed here.
parts_section() {
    echo "== the 27 parts' ids through the parent's recipe chain (each consumed by a carried recipe) =="
    local neg="" rc=0
    if [ "$PARTS_NEGATIVE" = 1 ] || { [ "$SELFTEST" = 1 ] && [ "$PARTS_ONLY" != 1 ] && [ "$FIRE_ONLY" != 1 ]; }; then
        neg="--negative"
    fi
    python3 -u "$PORT/tools/recipe_check.py" "$SOCK" "$CTL" 36 64 8 --parts $neg || rc=$?
    if [ "$rc" -ne 0 ]; then
        echo "FAIL: the parts recipe leg exited $rc (the driver's own FAIL line is above)"
        exit 1
    fi
}

echo "== launch (The End arena, both packages) =="
launch
arena

# The hosted SELFTEST step runs the harness with SELFTEST=1 and requires a FAIL that
# carries its marker. The newest family's assertion is the one inverted (slice 5 set the
# precedent for the fire leg); the parts leg is inverted here, first, so the leg ends in
# minutes instead of after the whole scenario. `FIRE_ONLY=1 SELFTEST=1` still reaches the
# fire inversion.
if [ "$SELFTEST" = 1 ] && [ "$PARTS_ONLY" != 1 ] && [ "$FIRE_ONLY" != 1 ]; then
    parts_section
    echo "SELFTEST unexpectedly passed the parts inversion"
    exit 0
fi

# How many dropped items of ITEM are near the player (the lava pool is a few blocks away).
dropped() { # dropped ITEM
    ctl entities 12 item | jq -r --arg id "$1" '[.entities[] | select(.item.item == $id)] | length'
}
# Summon one item entity well above the pool, so it falls into the lava as a player's drop would.
# Each summon is proved by its own reply: `/summon` answers "Summoned new <name>" when it worked,
# and `ctl command` answers ok:true even for a command the game refuses (the gamerule trap), so
# the chat line — not `ok` — is the setup's assertion. (Summoned *inside* the lava an item dies
# before anything can be asserted; from this height it falls in over a few seconds.)
summon_item() { # summon_item ITEM X Y Z
    local reply
    reply=$(ctl command "summon minecraft:item $2 72.5 $3 {Item:{id:\"$1\",count:1}}")
    case "$reply" in
        *"Summoned new"*) ;;
        *) fail "the setup could not summon $1: $reply" ;;
    esac
}

fire_section() {
    echo "== slice 5: a dropped disk and storage block survive lava, as upstream declares them =="
    # Gap 8 (an omission the jar does not have). Upstream gives a disk and a storage block
    # `fireResistant()` (`*StorageDiskItem`, `*StorageBlockBlockItem`) and leaves a part
    # (`SimpleItem`) and the
    # energizer (`NetworkNodeBlockItem` over `BlockConstants.PROPERTIES`) alone. At 26.3 the
    # declaration is the `minecraft:damage_resistant` component naming `#minecraft:is_fire` — the
    # spelling vanilla's own `minecraft:netherite_ingot` uses, which the engine reads as
    # `ItemInfo.fire_resistant` — so a dropped item entity in lava takes no damage. The
    # differential is inside the run: the same pool destroys a part and a vanilla diamond.
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl command "execute in minecraft:the_end run tp @s 46.5 64 21.5" >/dev/null
    ctl wait 8
    # A contained pool: the arena floor is stone at y=63, so a 5×5 stone plate at y=64 with its
    # middle 3×3 replaced by lava source blocks cannot flow down or sideways.
    ctl command "execute in minecraft:the_end run fill 44 64 15 48 64 19 minecraft:stone"
    ctl command "execute in minecraft:the_end run fill 45 64 16 47 64 18 minecraft:lava"
    ctl wait 8
    expect_state 46 64 17 'minecraft:lava'
    expect_state 44 64 15 'minecraft:stone'
    # Three families' disks, a storage block, a part and a vanilla control, each above its own
    # cell of the pool.
    summon_item refinedtypes:64k_energy_storage_disk 45.5 16.5
    summon_item refinedtypes:1k_soul_storage_disk 46.5 16.5
    summon_item refinedtypes:1024b_source_storage_disk 47.5 16.5
    summon_item refinedtypes:64k_energy_storage_block 45.5 17.5
    summon_item refinedtypes:64k_energy_storage_part 46.5 17.5
    summon_item minecraft:diamond 47.5 17.5
    ctl wait 4
    echo "  in the world above the pool: $(ctl entities 12 item | jq -c '[.entities[] | .item.item]')"
    # The four that are fire resistant cannot die in the air, so they are the setup's proof that
    # the summon path worked and they are in the world; the two the pool will destroy are proved
    # by their own summon replies above (they may already be gone by now, which is the point).
    for item in refinedtypes:64k_energy_storage_disk refinedtypes:1k_soul_storage_disk \
                refinedtypes:1024b_source_storage_disk refinedtypes:64k_energy_storage_block; do
        [ "$(dropped "$item")" = 1 ] \
            || fail "the setup did not keep $item in the world before the drop: $(ctl entities 12 item | jq -c '[.entities[] | .item.item]')"
    done
    # They fall the seven blocks into the lava over a couple of seconds; the two that are not
    # fire resistant are gone a tick or two after they touch it, the four that are stay.
    ctl wait 60
    ENERGY_DISK=$(dropped refinedtypes:64k_energy_storage_disk)
    SOUL_DISK=$(dropped refinedtypes:1k_soul_storage_disk)
    SOURCE_DISK=$(dropped refinedtypes:1024b_source_storage_disk)
    STORAGE_BLOCK=$(dropped refinedtypes:64k_energy_storage_block)
    PART=$(dropped refinedtypes:64k_energy_storage_part)
    DIAMOND=$(dropped minecraft:diamond)
    echo "  after 60 ticks in lava: energy-disk=$ENERGY_DISK soul-disk=$SOUL_DISK source-disk=$SOURCE_DISK block=$STORAGE_BLOCK part=$PART diamond=$DIAMOND"
    if [ "$SELFTEST" = 1 ]; then
        echo "(selftest: asserting the disk was destroyed, which must fail)"
        [ "$ENERGY_DISK" = 0 ] \
            || fail "SELFTEST: the disk is still in the lava, so the assertion is alive"
        echo "SELFTEST unexpectedly saw the disk destroyed"
        exit 0
    fi
    [ "$ENERGY_DISK" = 1 ] || fail "a dropped 64k energy disk did not survive lava ($ENERGY_DISK alive)"
    [ "$SOUL_DISK" = 1 ] || fail "a dropped 1k soul disk did not survive lava ($SOUL_DISK alive)"
    [ "$SOURCE_DISK" = 1 ] || fail "a dropped 1024b source disk did not survive lava ($SOURCE_DISK alive)"
    [ "$STORAGE_BLOCK" = 1 ] || fail "a dropped 64k storage block did not survive lava ($STORAGE_BLOCK alive)"
    # `ctl entities` answers `.pos` (not `.position`); each survivor must lie inside the pool
    # (x 44..48, z 15..19), or it survived somewhere that is not lava and the leg proves nothing.
    POS=$(ctl entities 12 item |
        jq -c '[.entities[] | select(.item.item | startswith("refinedtypes:")) | {item: .item.item, pos}]')
    echo "  the survivors lie at $POS"
    OUTSIDE=$(jq -r '[.[] | select(.pos[0] < 44 or .pos[0] > 48 or .pos[2] < 15 or .pos[2] > 19) | .item] | join(",")' <<<"$POS")
    [ -z "$OUTSIDE" ] || fail "a survivor lies outside the lava pool: $OUTSIDE ($POS)"
    # The in-mod differential: a part is the same mod's item without the declaration upstream
    # does not give it, and it is destroyed exactly as the vanilla control is.
    [ "$PART" = 0 ] || fail "a dropped storage part survived lava ($PART alive): upstream's SimpleItem is not fire resistant"
    [ "$DIAMOND" = 0 ] || fail "a dropped diamond survived lava ($DIAMOND alive): the control is not a control"
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl wait 4
}

# The ids actually carrying fire resistance, read from the shipped declarations rather
# than retyped from the tier names. At 26.3 `Item.Properties.fireResistant()` is spelled
# `minecraft:damage_resistant` over `#minecraft:is_fire` (there is no
# `minecraft:fire_resistant` component). Both the item and block declaration folders
# are read; a file whose patch names a different damage type is deliberately skipped,
# so the enumeration is the same data the content planner loads at startup.
fire_ids() {
    local d f
    for d in item block; do
        for f in "$PORT"/data/refinedtypes/horizon/$d/*.json; do
            [ "$(jq -r '.components["minecraft:damage_resistant"].types // empty' "$f")" = '#minecraft:is_fire' ] \
                && echo "refinedtypes:$(basename "$f" .json)"
        done
    done
}

# expect_fire ID LABEL NEG_ID: summon one item above the contained lava pool, wait a
# bounded 60 ticks for it to fall in and burn if it is not fire resistant, then assert
# that a *parsed* `ctl entities 12 item` reply holds exactly one entity whose `.item.item`
# is that id. The entity list is cleared first, so a survivor of an earlier id cannot
# satisfy this one's assertion. The summon reply is asserted (`ctl command` answers
# ok:true even for a command the game refuses), so a failed setup cannot pass vacuously.
expect_fire() { # expect_fire ID LABEL NEG_ID
    local id=$1 label=$2 neg_id=$3 reply count
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl wait 4
    reply=$(ctl command "summon minecraft:item 46.5 72.5 17.5 {Item:{id:\"$id\",count:1}}")
    case "$reply" in
        *"Summoned new"*) ;;
        *) fail "the setup could not summon $id: $reply" ;;
    esac
    ctl wait 60
    count=$(ctl entities 12 item | jq -r --arg id "$id" '[.entities[] | select(.item.item == $id)] | length')
    echo "  [$label] $id: alive=$count"
    if [ "$FIRE_NEGATIVE" = 1 ] && [ "$id" = "$neg_id" ]; then
        echo "(fire-negative: asserting $id was destroyed, which must fail)"
        [ "$count" = 0 ] \
            || fail "FIRE_NEGATIVE: $id survived lava ($count alive), so the assertion is alive"
        echo "FIRE_NEGATIVE unexpectedly saw $id destroyed"
        exit 0
    fi
    [ "$count" = 1 ] \
        || fail "$id did not survive lava ($count alive): $(ctl entities 12 item | jq -c '[.entities[] | .item.item]')"
}

full_fire_section() {
    echo "== slice 9 (evidence only): every one of the 60 fire-resistant declarations survives lava =="
    local -a ids=()
    mapfile -t ids < <(fire_ids)
    [ "${#ids[@]}" = 60 ] || fail "found ${#ids[@]} fire-resistant declarations, expected 60"
    local neg_id=${ids[0]}
    # The same contained pool as slice 5: a stone plate at y=64 in the End with its middle
    # 3x3 replaced by lava source blocks, so nothing flows away and nothing else is in range.
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl command "execute in minecraft:the_end run tp @s 46.5 64 21.5" >/dev/null
    ctl wait 8
    ctl command "execute in minecraft:the_end run fill 44 64 15 48 64 19 minecraft:stone"
    ctl command "execute in minecraft:the_end run fill 45 64 16 47 64 18 minecraft:lava"
    ctl wait 8
    expect_state 46 64 17 'minecraft:lava'
    expect_state 44 64 15 'minecraft:stone'
    local i id count
    for i in "${!ids[@]}"; do
        expect_fire "${ids[$i]}" "$((i + 1))/${#ids[@]}" "$neg_id"
    done
    echo "  all ${#ids[@]} fire-resistant declarations asserted"
    # Outside controls, in the same pool: an undeclared part (upstream's SimpleItem) and
    # a vanilla diamond must both be destroyed. They are cleared between the two so a
    # survivor from one cannot be mistaken for the other.
    for id in refinedtypes:64k_energy_storage_part minecraft:diamond; do
        ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
        ctl wait 4
        summon_item "$id" 46.5 17.5
        ctl wait 60
        count=$(ctl entities 12 item | jq -r --arg id "$id" '[.entities[] | select(.item.item == $id)] | length')
        echo "  control $id: alive=$count"
        [ "$count" = 0 ] || fail "the control $id survived lava ($count alive): the outside control is not a control"
    done
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl wait 4
}

# The ids that do NOT carry fire resistance, read from the same shipped declarations as
# fire_ids() — the complement of that set. The 88 declarations partition into 60 with
# `minecraft:damage_resistant: {types: "#minecraft:is_fire"}` and 28 without it: 27 parts
# (`SimpleItem` upstream) and the network energizer's block item (`NetworkNodeBlockItem`).
# Enumerating by absence means a declaration that wrongly gained the component drops out
# of this leg and breaks the expected-28 assertion, so the split is proved, not assumed.
plain_ids() {
    local d f
    for d in item block; do
        for f in "$PORT"/data/refinedtypes/horizon/$d/*.json; do
            [ "$(jq -r '.components["minecraft:damage_resistant"].types // empty' "$f")" != '#minecraft:is_fire' ] \
                && echo "refinedtypes:$(basename "$f" .json)"
        done
    done
}

# plain_alive ID: clear the item entities, summon one ID above the contained lava pool,
# wait a bounded 60 ticks for it to fall in and burn if it is not fire resistant, and echo
# the count of entities whose parsed `.item.item` is ID. The summon is proved by its own
# "Summoned new" chat reply: `ctl command` answers ok:true even for a command the game
# refuses, so a failed setup cannot satisfy an "alive=0" assertion vacuously.
plain_alive() {
    local id=$1 reply
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl wait 4 >/dev/null
    reply=$(ctl command "summon minecraft:item 46.5 72.5 17.5 {Item:{id:\"$id\",count:1}}")
    case "$reply" in
        *"Summoned new"*) ;;
        *) fail "the setup could not summon $id: $reply" ;;
    esac
    # Both waits must be silenced: `ctl wait` prints its `{"ok":true,"ticks":…}` reply to
    # stdout, and the caller captures this function's stdout as the parsed entity count.
    ctl wait 60 >/dev/null
    ctl entities 12 item | jq -r --arg id "$id" '[.entities[] | select(.item.item == $id)] | length'
}

# expect_plain ID LABEL NEG_ID: a plain declaration must be destroyed by the lava (0 alive).
# PLAIN_NEGATIVE inverts exactly one id (it must survive, 1 alive) and ends the leg EXIT:1,
# proving the per-id assertion is alive rather than a setup that always destroys everything.
expect_plain() { # expect_plain ID LABEL NEG_ID
    local id=$1 label=$2 neg_id=$3 count
    count=$(plain_alive "$id")
    echo "  [$label] $id: alive=$count"
    if [ "$PLAIN_NEGATIVE" = 1 ] && [ "$id" = "$neg_id" ]; then
        echo "(plain-negative: asserting $id survived lava, which must fail)"
        [ "$count" = 1 ] \
            || fail "PLAIN_NEGATIVE: $id was destroyed ($count alive), so the assertion is alive"
        echo "PLAIN_NEGATIVE unexpectedly saw $id survive lava"
        exit 0
    fi
    [ "$count" = 0 ] \
        || fail "$id survived lava ($count alive): upstream declares no fire resistance for it"
}

plain_section() {
    echo "== slice 10 (evidence only): every one of the 28 non-fire-resistant declarations burns in lava =="
    local -a ids=()
    mapfile -t ids < <(plain_ids)
    [ "${#ids[@]}" = 28 ] || fail "found ${#ids[@]} plain declarations, expected 28"
    local neg_id=${ids[0]}
    # The same contained pool as slice 5/9: a stone plate at y=64 in the End with its middle
    # 3x3 replaced by lava source blocks, so nothing flows away and nothing else is in range.
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl command "execute in minecraft:the_end run tp @s 46.5 64 21.5" >/dev/null
    ctl wait 8
    ctl command "execute in minecraft:the_end run fill 44 64 15 48 64 19 minecraft:stone"
    ctl command "execute in minecraft:the_end run fill 45 64 16 47 64 18 minecraft:lava"
    ctl wait 8
    expect_state 46 64 17 'minecraft:lava'
    expect_state 44 64 15 'minecraft:stone'
    # The positive control, before the loop: a declared fire-resistant disk must survive
    # this very pool, or all 28 "alive=0" results would pass vacuously on a broken setup.
    local count
    count=$(plain_alive refinedtypes:64k_energy_storage_disk)
    echo "  positive control refinedtypes:64k_energy_storage_disk: alive=$count"
    [ "$count" = 1 ] \
        || fail "the positive control 64k_energy_storage_disk was destroyed ($count alive): the pool is not burning or the setup is broken"
    local i
    for i in "${!ids[@]}"; do
        expect_plain "${ids[$i]}" "$((i + 1))/${#ids[@]}" "$neg_id"
    done
    echo "  all ${#ids[@]} plain declarations asserted"
    # Re-run the control after the loop, so a setup that only worked at the start cannot
    # let a later stretch of vacuous "alive=0" results through.
    count=$(plain_alive refinedtypes:64k_energy_storage_disk)
    echo "  positive control refinedtypes:64k_energy_storage_disk (after): alive=$count"
    [ "$count" = 1 ] \
        || fail "the positive control 64k_energy_storage_disk was destroyed after the loop ($count alive)"
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl wait 4
}

# --- evidence-only slice 11: full break-carry and restore of the 30 storage blocks ---

# The 30 storage-block ids: every shipped loot table except the energizer's. loot_ids()
# already asserts each table names its own path id, so this is the shipped data, not a list
# retyped from the tier names.
storage_block_ids() {
    local id
    while IFS= read -r id; do
        [ "$id" = refinedtypes:network_energizer ] || echo "$id"
    done < <(loot_ids)
}

# The family a storage-block id names (the insert command needs it).
block_family() { # block_family ID
    case "$1" in
        *_energy_storage_block) echo energy ;;
        *_soul_storage_block) echo soul ;;
        *_source_storage_block) echo source ;;
        *) fail "cannot name the family of $1" ;;
    esac
}

# The NEWEST /refinedtypes reply matching PATTERN. The control socket returns chat
# newest-first (chat.rs::recent_lines takes .iter().take(n)), so grep -m1 is the newest
# reply only — never a stale line from an earlier id.
block_reply() { # block_reply PATTERN
    ctl messages 12 | jq -r '.chat[]' | grep -m1 -E "$1" || true
}

# This block's own /refinedtypes info line, the newest such reply only.
block_info() { # block_info X Y Z
    say "refinedtypes info $1 $2 $3"
    ctl wait 6 >/dev/null
    block_reply 'Refined Types network|No Refined Storage'
}

# A creative store is always full: `CreativeStorageImpl.getStored()` is Long.MAX_VALUE.
CREATIVE_SENTINEL=9223372036854775807

# expect_block_amount ID X Y Z LABEL NEG_ID: the full slice-3 shape for one block. The
# three network cells are rebuilt fresh so no earlier block can be on this network; item
# entities and the inventory are cleared so no earlier drop can be held. The stored `Amount`,
# the drop's `block_entity_data`, the restored block's saved Amount and the newest
# `/refinedtypes info` line are all asserted from PARSED replies, never from "no error".
expect_block_amount() { # expect_block_amount ID X Y Z LABEL NEG_ID
    local id=$1 x=$2 y=$3 z=$4 label=$5 neg_id=$6
    local family line stored0 cap kind amount saved_expected expected reply got saved
    local broken drops held after restored fresh stored_after
    local cx=$((x - 2)) wx=$((x - 1)) cell
    family=$(block_family "$id")

    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    for cell in "$cx" "$wx" "$x"; do
        ctl command "execute in minecraft:the_end run setblock $cell $y $z minecraft:air" >/dev/null
    done
    ctl command "execute in minecraft:the_end run setblock $cx $y $z refinedstorage:controller" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $wx $y $z refinedstorage:cable" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $x $y $z $id" >/dev/null
    ctl wait 16
    got=$(ctl block "$x" "$y" "$z" | jq -r '.block // empty')
    [ "$got" = "$id" ] || fail "setblock $id at $x,$y,$z left '$got'"

    # Read the tier's declared capacity from the game's own info line, not from the tier
    # name. `describe` prints stored/capacity, with `infinite` for both creative fields and
    # for an infinite capacity: `infinite/infinite` is creative, `N/infinite` is infinite.
    line=$(block_info "$x" "$y" "$z")
    echo "  [$label] $id setup: $line"
    stored0=$(sed -n "s/.* $family \([^ ;]*\)\/\([^ ;]*\).*/\1/p" <<<"$line" | head -1)
    cap=$(sed -n "s/.* $family \([^ ;]*\)\/\([^ ;]*\).*/\2/p" <<<"$line" | head -1)
    [ -n "$cap" ] || fail "no $family stored/capacity in the info line: $line"
    case "$stored0" in
        infinite) kind=creative ;;
        *) [ "$cap" = infinite ] && kind=infinite || kind=finite ;;
    esac
    case "$kind" in
        creative) amount=1; saved_expected=$CREATIVE_SENTINEL; expected="infinite/infinite" ;;
        infinite) amount=5000; saved_expected=5000; expected="5000/infinite" ;;
        finite)   amount=$((cap / 4)); [ "$amount" -lt 1 ] && amount=1
                  saved_expected=$amount; expected="$amount/$cap" ;;
    esac

    # Insert for EVERY tier, creative included. A creative store takes the deposit but stays
    # full: `insert` reports `amount` as taken and `write_back` persists `store.stored()` —
    # Long.MAX_VALUE — into the block entity. So the creative block DOES gain a saved Amount
    # (the sentinel); skipping the insert leaves it with empty data and no Amount to read
    # (measured, e2e-blockamount-red-noinsert.log). The reply asserts the amount was taken.
    say "refinedtypes insert $x $y $z $family $amount"
    ctl wait 6 >/dev/null
    reply=$(block_reply "Deposited|The network took|network is offline|No Refined Storage")
    echo "  [$label] $id deposit: $reply"
    case "$reply" in
        "Deposited $amount $family"*) ;;
        *) fail "$id did not take the $family $amount: $reply" ;;
    esac

    saved=$(ctl command "data get block $x $y $z Amount" | jq -r '.chat[0] // empty')
    echo "  [$label] $id saved: $saved"
    case "$saved" in
        *"$saved_expected"L*) ;;
        *) fail "$id's own saved Amount is not $saved_expected: $saved" ;;
    esac

    # Break with the tool its tag declares, in survival (a creative break drops nothing).
    tool_up
    ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 1)).5" >/dev/null
    ctl wait 6
    broken=$(ctl break "$x" "$y" "$z" --timeout 90) || fail "the break of $id failed: $broken"
    drops=$(echo "$broken" | jq -c '.drops // {}')
    echo "  [$label] $id break: $drops"
    [ "$(echo "$broken" | jq -r --arg i "$id" '.drops[$i] // 0')" = 1 ] \
        || fail "$id did not drop itself for a pickaxe: $drops"

    pickup "$id" "$x" "$y" "$z"
    held=$(ctl command "data get entity @s SelectedItem" | jq -r '.chat[0] // empty')
    echo "  [$label] $id drop: $(head -c 340 <<<"$held")"
    case "$held" in
        *block_entity_data*) ;;
        *) fail "the dropped $id item carries no block_entity_data: $held" ;;
    esac
    case "$held" in
        *refinedtypes:node*) ;;
        *) fail "the dropped $id item's block_entity_data does not name refinedtypes:node: $held" ;;
    esac
    case "$held" in
        *"Amount: $saved_expected"L*) ;;
        *) fail "the dropped $id item does not carry Amount $saved_expected: $held" ;;
    esac

    place_item "$x" "$y" "$z" "$id"
    after=$(block_info "$x" "$y" "$z")
    echo "  [$label] $id restored: $after"
    case "$after" in
        *"$family $expected"*) ;;
        *) fail "$id did not restore to $family $expected: $after" ;;
    esac
    restored=$(ctl command "data get block $x $y $z Amount" | jq -r '.chat[0] // empty')
    echo "  [$label] $id restored saved: $restored"
    case "$restored" in
        *"$saved_expected"L*) ;;
        *) fail "the restored $id block's saved Amount is not $saved_expected: $restored" ;;
    esac

    if [ "$BLOCKAMOUNT_NEGATIVE" = 1 ] && [ "$id" = "$neg_id" ]; then
        stored_after=$(sed -n "s/.* $family \([^ ;]*\)\/\([^ ;]*\).*/\1/p" <<<"$after" | head -1)
        echo "(blockamount-negative: asserting $id restored empty, which must fail)"
        [ "$stored_after" = 0 ] \
            || fail "BLOCKAMOUNT_NEGATIVE: $id restored reads $stored_after/$cap, so the assertion is alive"
        echo "BLOCKAMOUNT_NEGATIVE unexpectedly saw $id restore empty"
        exit 0
    fi

    # The differential: a freshly given block places 0, not the carried amount. A creative
    # block is full from creation, so it has no empty differential to compare against.
    if [ "$kind" != creative ]; then
        ctl command "gamemode creative @s" >/dev/null
        ctl command "clear @s" >/dev/null
        ctl command "execute in minecraft:the_end run setblock $x $y $z minecraft:air" >/dev/null
        ctl wait 4
        ctl give "$id" 1 >/dev/null
        ctl wait 4
        place_item "$x" "$y" "$z" "$id"
        fresh=$(block_info "$x" "$y" "$z")
        echo "  [$label] $id fresh: $fresh"
        case "$fresh" in
            *"$family 0/$cap"*) ;;
            *) fail "a fresh $id did not place empty (0/$cap): $fresh" ;;
        esac
    else
        echo "  [$label] $id: creative — always full (infinite/infinite); no empty differential"
    fi
    echo "  [$label] $id: carried $saved_expected -> restored $expected"
}

blockamount_section() {
    echo "== slice 11 (evidence only): every storage block's own item carries its amount back =="
    local -a ids=()
    local id neg_id="" i
    mapfile -t ids < <(storage_block_ids)
    [ "${#ids[@]}" = 30 ] || fail "found ${#ids[@]} storage blocks, expected 30"
    # The negative inverts a finite id: creative has no empty restore to invert and infinite
    # still reports a numeric stored amount, but a finite one is the cleanest witness.
    for id in "${ids[@]}"; do
        case "$id" in
            *creative*|*infinite*) ;;
            *) neg_id=$id; break ;;
        esac
    done
    [ -n "$neg_id" ] || fail "no finite storage block to invert"
    # Set survival once; every expect_block_amount re-applies it via tool_up. The three cells
    # at x=32,33,34 z=22 are inside the arena floor and clear of every other section's blocks
    # (main 40-45/z0, slice 3 50-56/z0, menu 36-49/z2, loot 46/z0, lava pool 44-48/z15-19).
    ctl command "gamemode survival @s" >/dev/null
    ctl command "effect give @s minecraft:resistance 900 4 true" >/dev/null
    ctl command "effect give @s minecraft:regeneration 900 4 true" >/dev/null
    for i in "${!ids[@]}"; do
        expect_block_amount "${ids[$i]}" 34 64 22 "$((i + 1))/${#ids[@]}" "$neg_id"
    done
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    echo "  all ${#ids[@]} storage blocks' break-carry and restore asserted"
}

# --- evidence-only slice 12: full amount-carry of the 30 storage disks ---

# The 30 storage-disk ids: all values of the three shipped *_storage_disks.json tag files
# (the energy file's bare strings and the soul/source files' {id,required:false} objects —
# tag_ids reads both shapes). These are the ids the package declares as disks, not a list
# retyped from the tier names.
disk_ids() {
    local dir=$PORT/data/refinedtypes/tags/item
    tag_ids "$dir/energy_storage_disks.json"
    tag_ids "$dir/soul_storage_disks.json"
    tag_ids "$dir/source_storage_disks.json"
}

# The family a storage-disk id names (the insert command needs it).
disk_family() { # disk_family ID
    case "$1" in
        *_energy_storage_disk) echo energy ;;
        *_soul_storage_disk) echo soul ;;
        *_source_storage_disk) echo source ;;
        *) fail "cannot name the family of $1" ;;
    esac
}

# The NEWEST /refinedtypes reply matching PATTERN. ctl's chat is newest-first, so
# grep -m1 is the newest reply only, never a stale line from an earlier id. A ctl reply can
# transiently carry no chat array under load (`.chat[]` then errors on null), so retry a few
# ticks: the game log still has the line, and a parsed reply is the only evidence accepted.
disk_reply() { # disk_reply PATTERN
    local i out
    for i in 1 2 3 4; do
        out=$(ctl messages 12 | jq -r '.chat[]? // empty' 2>/dev/null | grep -m1 -E "$1" || true)
        [ -n "$out" ] && { echo "$out"; return 0; }
        ctl wait 3 >/dev/null
    done
    return 0
}

# This disk network's /refinedtypes info line, the newest such reply only.
disk_info() { # disk_info X Y Z
    say "refinedtypes info $1 $2 $3"
    ctl wait 6 >/dev/null
    disk_reply 'Refined Types network|No Refined Storage'
}

# expect_disk_amount ID X Y Z LABEL NEG_ID: for one disk, on a fresh one-block network,
# prove that the amount inserted into the parent's drive is written back into the disk's
# refinedtypes:stored component, that taking the disk out of the drive (a survival break
# returns its disks on the drive item) carries that component, and that re-inserting it
# (re-placing the drive) restores the amount over the tier's declared capacity. A freshly
# given disk reads 0. Every read is a parsed, newest reply — never "no error".
# Right-click ID into the drive at X Y Z, retried: a click is occasionally lost
# under load (measured: the 1048576k disk in slice 13, the creative disk in run
# 50210995389, and the 2097152k soul disk on its re-insert in run 50455538337,
# where three plain retries were not enough). Each attempt now closes any open
# screen, re-aims with a teleport, reselects the disk, proves it is held, clicks
# and proves the insert from the parsed drive contents, never from the absence
# of an error.
disk_into_drive() { # disk_into_drive ID X Y Z
    local id=$1 x=$2 y=$3 z=$4 i held
    for i in 1 2 3 4 5; do
        ctl close >/dev/null 2>&1 || true
        ctl tp "$x.5" "$y" "$((z + 2)).5" >/dev/null
        ctl wait 4 >/dev/null
        ctl select "$id" >/dev/null 2>&1 || true
        ctl wait 2 >/dev/null
        held=$(ctl inventory | jq -r '.held.item // ""')
        [ "$held" = "$id" ] || echo "  drive click attempt $i: $id is not held ($held)"
        ctl interact "$x" "$y" "$z" >/dev/null || true
        ctl wait 8 >/dev/null
        [ "$(count_of "$id")" = 0 ] && return 0
        echo "  drive click attempt $i: $id still in hand (drive: $(slots "$x" "$y" "$z" 2>/dev/null | head -c 200))"
    done
    return 1
}

expect_disk_amount() { # expect_disk_amount ID X Y Z LABEL NEG_ID
    local id=$1 x=$2 y=$3 z=$4 label=$5 neg_id=$6
    local family line stored0 cap kind amount component expected reply nbt held broken drops after stored_after
    local cx=$((x - 2)) wx=$((x - 1)) cell
    family=$(disk_family "$id")

    # Fresh network and inventory; clear the three cells, item entities and the inventory so
    # no earlier disk's amount, drop or held stack can satisfy this one's assertions.
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    for cell in "$cx" "$wx" "$x"; do
        ctl command "execute in minecraft:the_end run setblock $cell $y $z minecraft:air" >/dev/null
    done
    ctl command "execute in minecraft:the_end run setblock $cx $y $z refinedstorage:controller" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $wx $y $z refinedstorage:cable" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $x $y $z refinedstorage:disk_drive" >/dev/null
    ctl wait 16 >/dev/null

    # Give the disk and right-click it into the parent's drive (the add-on's hook).
    ctl give "$id" 1 >/dev/null
    ctl wait 4 >/dev/null
    ctl select "$id" >/dev/null
    ctl wait 4 >/dev/null
    ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 2)).5" >/dev/null
    ctl wait 4 >/dev/null
    disk_into_drive "$id" "$x" "$y" "$z" \
        || fail "$id stayed in the hand after the drive click: $(ctl inventory | jq -c '[.hotbar[] | select(.item != null)]')"
    slots "$x" "$y" "$z" | jq -e --arg id "$id" '[.[] | select(.item == $id)] | length == 1' >/dev/null \
        || fail "the parent's drive does not hold $id: $(slots "$x" "$y" "$z")"

    # The differential: a freshly given disk in the drive holds 0. Read the tier's declared
    # capacity from the game's own info line, not from the id. infinite/infinite is creative,
    # 0/infinite an infinite tier, 0/CAP a finite one.
    line=$(disk_info "$x" "$y" "$z")
    echo "  [$label] $id fresh-in-drive: $line"
    stored0=$(sed -n "s/.* $family \([^ ;]*\)\/\([^ ;]*\).*/\1/p" <<<"$line" | head -1)
    cap=$(sed -n "s/.* $family \([^ ;]*\)\/\([^ ;]*\).*/\2/p" <<<"$line" | head -1)
    [ -n "$cap" ] || fail "no $family stored/capacity in the info line: $line"
    case "$stored0:$cap" in
        infinite:infinite) kind=creative ;;
        *:infinite) kind=infinite ;;
        *) kind=finite ;;
    esac
    # Differential: a fresh finite/infinite disk reads 0/<cap>. A creative disk is full from
    # creation (Long.MAX_VALUE) and has no empty differential — its fresh line must be
    # infinite/infinite, which is already what selected kind=creative above.
    case "$kind" in
        creative) ;;
        *) [ "$stored0" = 0 ] || fail "a fresh $id in the drive does not read 0: $line" ;;
    esac
    case "$kind" in
        creative) amount=1; component=$CREATIVE_SENTINEL; expected="infinite/infinite" ;;
        infinite) amount=5000; component=5000; expected="5000/infinite" ;;
        finite)   amount=$((cap / 4)); [ "$amount" -lt 1 ] && amount=1
                  component=$amount; expected="$amount/$cap" ;;
    esac

    # Insert the tier-appropriate amount into the network (the disk is its only storage).
    say "refinedtypes insert $x $y $z $family $amount"
    ctl wait 6 >/dev/null
    reply=$(disk_reply "Deposited|The network took|network is offline|No Refined Storage")
    echo "  [$label] $id deposit: $reply"
    case "$reply" in
        "Deposited $amount $family"*) ;;
        *) fail "$id did not take the $family $amount: $reply" ;;
    esac

    # insert() calls write_back(), which persists the amount onto the item in the drive. Read
    # it straight from the drive block entity's Items list (the key the parent's own harness
    # uses for disks). A disk missing the component, or holding another amount, fails here.
    nbt=$(ctl command "data get block $x $y $z Items" | jq -r '.chat[0] // empty')
    echo "  [$label] $id in-drive component: $(head -c 360 <<<"$nbt")"
    case "$nbt" in
        *"$id"*) ;;
        *) fail "the drive's Items does not name $id: $nbt" ;;
    esac
    grep -qE "refinedtypes:stored\"?[[:space:]]*:[[:space:]]*$component(L)?" <<<"$nbt" \
        || fail "$id in the drive does not carry refinedtypes:stored $component: $nbt"

    # Take it back out: a survival break of the drive spills its disks as item entities (the
    # parent does NOT carry container contents on the drive item — DiskDrive is absent from
    # its carries_contents() list). Pick the disk itself up and parse the component that
    # travelled with it off the actual item.
    tool_up
    ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 1)).5" >/dev/null
    ctl wait 6 >/dev/null
    broken=$(ctl break "$x" "$y" "$z" --timeout 90) || fail "the drive break failed for $id: $broken"
    drops=$(echo "$broken" | jq -c '.drops // {}')
    echo "  [$label] $id drive break: $drops"
    [ "$(echo "$broken" | jq -r '.drops["refinedstorage:disk_drive"] // 0')" = 1 ] \
        || fail "the drive did not drop itself for $id: $drops"
    pickup "$id" "$x" "$y" "$z"
    held=$(ctl command "data get entity @s SelectedItem" | jq -r '.chat[0] // empty')
    echo "  [$label] $id taken out: $(head -c 400 <<<"$held")"
    grep -qE "\"id\": \"$id\"" <<<"$held" \
        || grep -qE "id: \"$id\"" <<<"$held" \
        || fail "the item taken out is not $id: $held"
    grep -qE "refinedtypes:stored\"?[[:space:]]*:[[:space:]]*$component(L)?" <<<"$held" \
        || fail "$id did not carry refinedtypes:stored $component out of the drive: $held"

    # Re-insert: a fresh drive plus a right-click with that same disk in hand, exactly as the
    # first insertion, so the network reads the amount again.
    ctl command "gamemode creative @s" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $x $y $z refinedstorage:disk_drive" >/dev/null
    ctl wait 8 >/dev/null
    ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 2)).5" >/dev/null
    ctl wait 4 >/dev/null
    disk_into_drive "$id" "$x" "$y" "$z" \
        || fail "$id stayed in the hand on the re-insert: $(ctl inventory | jq -c '[.hotbar[] | select(.item != null)]')"
    after=$(disk_info "$x" "$y" "$z")
    echo "  [$label] $id reinserted: $after"
    case "$after" in
        *"$family $expected"*) ;;
        *) fail "$id did not restore to $family $expected: $after" ;;
    esac

    if [ "$DISKAMOUNT_NEGATIVE" = 1 ] && [ "$id" = "$neg_id" ]; then
        stored_after=$(sed -n "s/.* $family \([^ ;]*\)\/\([^ ;]*\).*/\1/p" <<<"$after" | head -1)
        echo "(diskamount-negative: asserting $id restored empty, which must fail)"
        [ "$stored_after" = 0 ] \
            || fail "DISKAMOUNT_NEGATIVE: $id restored reads $stored_after/$cap, so the assertion is alive"
        echo "DISKAMOUNT_NEGATIVE unexpectedly saw $id restore empty"
        exit 0
    fi
    echo "  [$label] $id: carried $component -> restored $expected"
}

diskamount_section() {
    echo "== slice 12 (evidence only): every storage disk's amount rides in its component =="
    local -a ids=()
    local id neg_id="" i
    mapfile -t ids < <(disk_ids)
    [ "${#ids[@]}" = 30 ] || fail "found ${#ids[@]} storage disks, expected 30"
    for id in "${ids[@]}"; do
        case "$id" in
            *creative*|*infinite*) ;;
            *) neg_id=$id; break ;;
        esac
    done
    [ -n "$neg_id" ] || fail "no finite storage disk to invert"
    # x=32/33/34 z=20, inside the arena floor and clear of every other section's blocks
    # (main 40-45/z0, slice 3 50-56/z0, menu 36-49/z2, loot 46/z0, lava pool 44-48/z15-19,
    # blockamount 32-34/z22).
    for i in "${!ids[@]}"; do
        expect_disk_amount "${ids[$i]}" 34 64 20 "$((i + 1))/${#ids[@]}" "$neg_id"
    done
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    echo "  all ${#ids[@]} storage disks' amount carry asserted"
}

# --- evidence-only slice 13: drain-side write-back of the ten energy disks ---

# The ten energy disk ids, from the shipped tag file's bare strings (not a list retyped from
# the tier names). Only energy has a consumer at this pin.
energy_disk_ids() { tag_ids "$PORT/data/refinedtypes/tags/item/energy_storage_disks.json"; }

# The absolute game tick from a reply. `ctl wait 0` completes on the next poll and reports
# `self.ticks`, so this is a tick count read out of the replies themselves, never a nominal
# wait. The same helper is used at both ends of the drain window, so the round-trip offset
# between the stamp and the following NBT read cancels in the difference.
tickstamp() { ctl wait 0 | jq -r '.ticks // empty'; }

# The NEWEST /refinedtypes reply matching PATTERN, with bounded retries for the transient
# `ctl messages` replies that carry no chat array (the same guard as disk_reply).
drain_reply() {
    local i out
    for i in 1 2 3 4; do
        out=$(ctl messages 12 | jq -r '.chat[]? // empty' 2>/dev/null | grep -m1 -E "$1" || true)
        [ -n "$out" ] && { echo "$out"; return 0; }
        ctl wait 3 >/dev/null
    done
    return 0
}

# The numeric refinedtypes:stored out of an SNBT / data-get chat string.
drain_stored() { grep -oE 'refinedtypes:stored"?[[:space:]]*:[[:space:]]*[0-9]+L?' | grep -oE '[0-9]+' | head -1; }

# One tick-stamped sample of the disk's component in the drive's Items list: "<ticks> <stored>".
drain_sample() { # drain_sample X Y Z
    local t comp
    t=$(tickstamp)
    [ -n "$t" ] || fail "the wait reply carried no tick count for the drain sample"
    comp=$(ctl command "data get block $1 $2 $3 Items" | jq -r '.chat[0] // empty' | drain_stored)
    [ -n "$comp" ] || fail "no refinedtypes:stored in the drive's Items at $1,$2,$3"
    echo "$t $comp"
}

# A fresh one-block network at x=36..40 z=22 (clear of every other section's cells). With the
# energizer present the soul block's usage is charged to the disk; without it nothing draws.
drain_network() { # drain_network WITH_ENERGIZER
    local cell
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    for cell in 36 37 38 39 40; do
        ctl command "execute in minecraft:the_end run setblock $cell 64 22 minecraft:air" >/dev/null
    done
    ctl command "execute in minecraft:the_end run setblock 36 64 22 refinedstorage:controller" >/dev/null
    ctl command "execute in minecraft:the_end run setblock 37 64 22 refinedstorage:cable" >/dev/null
    ctl command "execute in minecraft:the_end run setblock 38 64 22 refinedstorage:disk_drive" >/dev/null
    if [ "$1" = 1 ]; then
        ctl command "execute in minecraft:the_end run setblock 39 64 22 refinedtypes:network_energizer" >/dev/null
    fi
    ctl command "execute in minecraft:the_end run setblock 40 64 22 refinedtypes:64k_soul_storage_block" >/dev/null
    ctl wait 16 >/dev/null
}

# Give the disk and right-click it into the parent's drive (the add-on's own hook).
drain_insert_disk() { # drain_insert_disk ID
    local id=$1 i
    ctl give "$id" 1 >/dev/null
    ctl wait 4 >/dev/null
    ctl select "$id" >/dev/null
    ctl wait 4 >/dev/null
    ctl command "execute in minecraft:the_end run tp @s 38.5 64 21.5" >/dev/null
    ctl wait 4 >/dev/null
    # Under load a right-click is occasionally lost (the give/select/click land across
    # ticks). Retry the click a bounded number of times, reselecting the disk each time;
    # the proof is that a click DID take the disk out of the hand and into the drive.
    for i in 1 2 3; do
        ctl interact 38 64 22 >/dev/null
        ctl wait 8 >/dev/null
        if [ "$(count_of "$id")" = 0 ] && \
           slots 38 64 22 | jq -e --arg id "$id" '[.[] | select(.item == $id)] | length == 1' >/dev/null; then
            return 0
        fi
        ctl select "$id" >/dev/null
        ctl wait 4 >/dev/null
    done
    fail "$id stayed in the hand after the drive clicks: $(ctl inventory | jq -c '[.hotbar[] | select(.item != null)]')"
}

# Take the disk back out: a survival break spills the drive's disks as item entities (the
# parent's Kind::carries_contents() excludes DiskDrive), then pick the disk itself up. Emit
# a tick stamp taken immediately after the break (before the pickup's many ticks) and the
# held stack's data-get line. The disk is off the network from the break onward, so its
# component is frozen from then on.
drain_take_out() { # drain_take_out ID
    local broken drops
    tool_up >/dev/null
    ctl command "execute in minecraft:the_end run tp @s 38.5 64 21.5" >/dev/null
    ctl wait 6 >/dev/null
    broken=$(ctl break 38 64 22 --timeout 90) || fail "the drive break failed for $1: $broken"
    drops=$(echo "$broken" | jq -c '.drops // {}')
    [ "$(echo "$broken" | jq -r '.drops["refinedstorage:disk_drive"] // 0')" = 1 ] \
        || fail "the drive did not drop itself for $1: $drops"
    echo "  drive break for $1: $drops" >&2
    tickstamp
    echo "  take-out: tick stamp taken before pickup" >&2
    pickup "$1" 38 64 22 >/dev/null
    ctl command "data get entity @s SelectedItem" | jq -r '.chat[0] // empty'
}

# expect_disk_drain ID LABEL NEG_ID: the full drain side for one energy disk. Two tick-stamped
# samples of the drive's refinedtypes:stored bracket the energizer's draw; the fall must equal
# the usage from the game's own info line times the elapsed ticks from the replies. The disk is
# then taken out and its frozen component is checked against the last sample, and a second,
# energizer-free network must keep the amount (the differential).
expect_disk_drain() { # expect_disk_drain ID LABEL NEG_ID
    local id=$1 label=$2 neg_id=$3
    local line stored0 cap usage kind amount reply t1 s1 t2 s2 tw elapsed fall expected
    local line2 comp2 out_comp tbreak held max_fall left tw2 drain_ticks
    local n=180

    # ---- pass 1: controller + cable + drive + energizer + soul block (the usage) ----
    drain_network 1
    drain_insert_disk "$id"
    line=$(disk_info 38 64 22)
    echo "  [$label] $id energized setup: $line"
    stored0=$(sed -n 's/.* energy \([^ ;]*\)\/\([^ ;]*\).*/\1/p' <<<"$line" | head -1)
    cap=$(sed -n 's/.* energy \([^ ;]*\)\/\([^ ;]*\).*/\2/p' <<<"$line" | head -1)
    usage=$(sed -n 's/.* usage \([0-9]*\) FE\/t.*/\1/p' <<<"$line" | head -1)
    [ -n "$cap" ] && [ -n "$usage" ] \
        || fail "no energy stored/capacity or usage in the info line: $line"
    case "$stored0:$cap" in
        infinite:infinite) kind=creative ;;
        *:infinite) kind=infinite ;;
        *) kind=finite ;;
    esac
    # A fresh finite/infinite disk reads 0 — the differential slice 12 proved. A creative
    # disk is full from creation and has no fresh-reads-0 differential; record that instead.
    if [ "$kind" = creative ]; then
        echo "  [$label] $id: creative — full from creation (infinite/infinite); no fresh-reads-0 differential"
    else
        [ "$stored0" = 0 ] || fail "a fresh $id in the drive does not read 0: $line"
    fi
    case "$kind" in
        creative) amount=1 ;;
        # Unbounded, but the drain runs from the sample to the break: 5,000 at 24 FE/t is
        # empty before the take-out (~210 ticks) and an empty store's item rightly carries
        # nothing. Give it room to survive the window.
        infinite) amount=100000 ;;
        finite)   amount=$((cap / 4)); [ "$amount" -lt 1 ] && amount=1 ;;
    esac

    say "refinedtypes insert 38 64 22 energy $amount"
    ctl wait 6 >/dev/null
    reply=$(drain_reply "Deposited|The network took|network is offline|No Refined Storage")
    echo "  [$label] $id deposit: $reply"
    case "$reply" in
        "Deposited $amount energy"*) ;;
        *) fail "$id did not take the energy $amount: $reply" ;;
    esac

    read -r t1 s1 <<<"$(drain_sample 38 64 22)"
    echo "  [$label] $id sample1: ticks=$t1 stored=$s1"
    tw=$(ctl wait "$n" | jq -r '.ticks // empty')
    [ -n "$tw" ] || fail "the wait reply carried no tick count after the drain"
    read -r t2 s2 <<<"$(drain_sample 38 64 22)"
    echo "  [$label] $id sample2: ticks=$t2 stored=$s2 (wait reply ticks=$tw)"
    elapsed=$((t2 - t1))
    [ "$elapsed" -gt 0 ] || fail "the replies report no elapsed ticks for $id: $t1 -> $t2"
    fall=$((s1 - s2))
    echo "  [$label] $id drained: usage=$usage FE/t reply-ticks=$elapsed fall=$fall"

    if [ "$DISKDRAIN_NEGATIVE" = 1 ] && [ "$id" = "$neg_id" ]; then
        echo "(diskdrain-negative: asserting $id kept $s1 over $elapsed ticks, which must fail)"
        [ "$fall" = 0 ] \
            || fail "DISKDRAIN_NEGATIVE: $id fell by $fall over $elapsed ticks, so the assertion is alive"
        echo "DISKDRAIN_NEGATIVE unexpectedly saw $id undrained"
        exit 0
    fi
    # The fall is exactly usage FE per tick, so it must be an exact multiple of the usage
    # from the game's own info line, and the number of ticks it represents must match the
    # elapsed ticks from the replies. A data-get and a tick stamp are separate ctl round
    # trips, so the stamps can sit one tick either side of the NBT read (measured 0-1 at
    # this pin); that one tick is the only slack, and it is read out of the same replies.
    if [ "$kind" = creative ]; then
        # A creative store is full from creation (Long.MAX_VALUE) and never decreases,
        # even though the soul block still gives the network a 6 FE/t usage. There is no
        # fall to time. Record that; do not force an empty differential.
        [ "$fall" -eq 0 ] \
            || fail "the creative $id fell by $fall even though a creative store never decreases"
        echo "  [$label] $id drain proof: creative store stays at $s2 (network usage $usage FE/t, but nothing to draw from it)"
    else
        [ $((fall % usage)) -eq 0 ] \
            || fail "$id fell by $fall FE, not a whole number of $usage FE/t ticks"
        drain_ticks=$((fall / usage))
        [ "$drain_ticks" -ge "$((elapsed - 1))" ] && [ "$drain_ticks" -le "$((elapsed + 1))" ] \
            || fail "$id fell by $fall FE = $drain_ticks ticks of $usage FE/t, but the replies span $elapsed ticks"
        echo "  [$label] $id drain proof: $fall FE = $drain_ticks x $usage FE/t, replies span $elapsed ticks"
    fi

    # The game's own info line must show the draw too, not just the disk's component.
    line2=$(disk_info 38 64 22)
    echo "  [$label] $id after the wait: $line2"
    if [ "$kind" = creative ]; then
        case "$line2" in
            *"energy infinite/infinite"*) ;;
            *) fail "the creative $id's info line is not full after the wait: $line2" ;;
        esac
    else
        left=$(sed -n 's/.* energy \([0-9]*\)\/.*/\1/p' <<<"$line2" | head -1)
        [ -n "$left" ] || fail "no energy amount in the post-drain info line: $line2"
    fi

    # Take the disk out; its component is frozen at the break. The extra fall since sample 2
    # is bounded by the usage times the ticks the replies report between sample 2 and the break.
    local take_out
    take_out=$(drain_take_out "$id") || fail "the take-out step failed for $id"
    tbreak=$(sed -n '1p' <<<"$take_out")
    held=$(sed -n '2p' <<<"$take_out")
    [ -n "$tbreak" ] && [ -n "$held" ] \
        || fail "the take-out step did not return a tick stamp and a held stack for $id: $take_out"
    out_comp=$(drain_stored <<<"$held")
    [ -n "$out_comp" ] || fail "the disk taken out carries no refinedtypes:stored: $held"
    max_fall=$((usage * (tbreak - t2)))
    [ "$out_comp" -le "$s2" ] \
        || fail "$id's component rose after sampling: $out_comp > $s2"
    [ "$out_comp" -ge "$((s2 - max_fall))" ] \
        || fail "$id's taken-out component fell from $s2 to $out_comp, more than $max_fall over the replies' $tbreak-$t2 ticks"
    echo "  [$label] $id taken out: stored=$out_comp (sample2=$s2, ticks to break=$((tbreak - t2)))"

    # ---- pass 2: the same insert with NO energizer — the amount must stay ----
    drain_network 0
    drain_insert_disk "$id"
    line=$(disk_info 38 64 22)
    echo "  [$label] $id no-energizer setup: $line"
    case "$kind" in
        creative) ;;
        *) [ "$(sed -n 's/.* energy \([^ ;]*\)\/.*/\1/p' <<<"$line" | head -1)" = 0 ] \
            || fail "a fresh $id does not read 0 on the no-energizer network: $line" ;;
    esac
    say "refinedtypes insert 38 64 22 energy $amount"
    ctl wait 6 >/dev/null
    reply=$(drain_reply "Deposited|The network took|network is offline|No Refined Storage")
    echo "  [$label] $id no-energizer deposit: $reply"
    case "$reply" in
        "Deposited $amount energy"*) ;;
        *) fail "$id did not take the deposit on the no-energizer network: $reply" ;;
    esac
    tw2=$(ctl wait "$n" | jq -r '.ticks // empty')
    [ -n "$tw2" ] || fail "the no-energizer wait reply carried no tick count"
    take_out=$(drain_take_out "$id") || fail "the no-energizer take-out step failed for $id"
    tbreak=$(sed -n '1p' <<<"$take_out")
    held=$(sed -n '2p' <<<"$take_out")
    [ -n "$tbreak" ] && [ -n "$held" ] \
        || fail "the no-energizer take-out did not return a tick stamp and a held stack for $id: $take_out"
    comp2=$(drain_stored <<<"$held")
    [ -n "$comp2" ] || fail "the disk taken out of the no-energizer network has no stored component: $held"
    case "$kind" in
        creative)
            [ "$comp2" = "$CREATIVE_SENTINEL" ] \
                || fail "the creative $id stopped being full on a no-energizer network: $comp2"
            echo "  [$label] $id: creative stays full (infinite/infinite) with no energizer" ;;
        *)
            [ "$comp2" = "$amount" ] \
                || fail "the no-energizer $id drained from $amount to $comp2 over $n ticks" ;;
    esac
    echo "  [$label] $id: $kind, inserted=$amount, usage=$usage FE/t, ticks=$elapsed, fell=$fall, no-energizer=$comp2"
}

diskdrain_section() {
    echo "== slice 13 (evidence only): every energy disk drains and writes the amount back =="
    local -a ids=()
    local id neg_id="" i
    mapfile -t ids < <(energy_disk_ids)
    [ "${#ids[@]}" = 10 ] || fail "found ${#ids[@]} energy disks, expected 10"
    if [ "$DISKDRAIN_PROBE" = 1 ]; then
        echo "  (probe: only the first id, ${ids[0]})"
        ids=("${ids[0]}")
    fi
    for id in "${ids[@]}"; do
        case "$id" in
            *creative*) ;;
            *) neg_id=$id; break ;;
        esac
    done
    [ -n "$neg_id" ] || fail "no finite energy disk to invert"
    # x=36..40 z=22, inside the arena floor and clear of every other section's cells
    # (main 40-45/z0, slice 3 50-56/z0, menu 36-49/z2, loot 46/z0, lava 44-48/z15-19,
    # blockamount 32-34/z22, diskamount 32-34/z20).
    for i in "${!ids[@]}"; do
        expect_disk_drain "${ids[$i]}" "$((i + 1))/${#ids[@]}" "$neg_id"
    done
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    echo "  all ${#ids[@]} energy disks' drain-side write-back asserted"
}

# --- evidence-only slice 14: drain-side write-back of the ten energy storage blocks ---

# The ten energy storage-block ids, from the shipped loot tables (not retyped from the tier
# names). storage_block_ids() already drops the energizer and loot_ids() already asserts each
# table names its own path id; filtering to the energy family leaves exactly the ten blocks the
# energizer can draw from (§Gaps item 6 excludes Source and Soul from consumers).
energy_block_ids() {
    local id
    while IFS= read -r id; do
        case "$id" in
            *_energy_storage_block) echo "$id" ;;
        esac
    done < <(storage_block_ids)
}

# The numeric Amount out of a `data get block X Y Z Amount` chat string
# ("34, 64, 22 has the following block data: 5000L" -> 5000). The coordinates carry no L
# suffix, so an integer followed by L selects the value alone (the creative sentinel is
# 9223372036854775807L).
blockdrain_amount() { grep -oE '[0-9]+L' | head -1 | tr -d L; }

# The numeric carried Amount out of a dropped block item's data-get line
# ("... block_entity_data: {Amount: 5000L, id: ...}" -> 5000).
blockdrain_carried() { grep -oE 'Amount: [0-9]+L' | grep -oE '[0-9]+' | head -1; }

# The NEWEST /refinedtypes reply matching PATTERN, with bounded retries for the transient
# `ctl messages` replies that carry no chat array (the same guard as disk_reply/drain_reply).
blockdrain_reply() {
    local i out
    for i in 1 2 3 4; do
        out=$(ctl messages 12 | jq -r '.chat[]? // empty' 2>/dev/null | grep -m1 -E "$1" || true)
        [ -n "$out" ] && { echo "$out"; return 0; }
        ctl wait 3 >/dev/null
    done
    return 0
}

# One tick-stamped sample of the energy block's saved Amount: "<ticks> <amount>". Both ends
# use the same tick stamp then NBT read, so the round-trip offsets cancel in the difference.
blockdrain_sample() { # blockdrain_sample X Y Z
    local t amt
    t=$(tickstamp)
    [ -n "$t" ] || fail "the wait reply carried no tick count for the block drain sample"
    amt=$(ctl command "data get block $1 $2 $3 Amount" | jq -r '.chat[0] // empty' | blockdrain_amount)
    [ -n "$amt" ] || fail "no saved Amount in the block at $1,$2,$3"
    echo "$t $amt"
}

# A fresh network at x=36..40 z=22 (inside the arena floor, clear of every other section's
# cells). With the energizer present the soul block's usage is charged to the block under test
# (set at x=38 by the caller); without it nothing draws.
blockdrain_network() { # blockdrain_network WITH_ENERGIZER
    local cell
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    for cell in 36 37 38 39 40; do
        ctl command "execute in minecraft:the_end run setblock $cell 64 22 minecraft:air" >/dev/null
    done
    ctl command "execute in minecraft:the_end run setblock 36 64 22 refinedstorage:controller" >/dev/null
    ctl command "execute in minecraft:the_end run setblock 37 64 22 refinedstorage:cable" >/dev/null
    if [ "$1" = 1 ]; then
        ctl command "execute in minecraft:the_end run setblock 39 64 22 refinedtypes:network_energizer" >/dev/null
    fi
    ctl command "execute in minecraft:the_end run setblock 40 64 22 refinedtypes:64k_soul_storage_block" >/dev/null
    ctl wait 16 >/dev/null
}

# Break the energy block at x=39 with a pickaxe, pick the drop up and emit a tick stamp taken
# immediately after the break plus the held stack's data-get line. The block is off the network
# from the break onward, so its carried Amount is frozen from then on.
blockdrain_take_out() { # blockdrain_take_out ID
    local id=$1 broken drops held
    tool_up >/dev/null
    ctl command "execute in minecraft:the_end run tp @s 38.5 64 21.5" >/dev/null
    ctl wait 6 >/dev/null
    broken=$(ctl break 38 64 22 --timeout 90) || fail "the block break failed for $id: $broken"
    drops=$(echo "$broken" | jq -c '.drops // {}')
    [ "$(echo "$broken" | jq -r --arg i "$id" '.drops[$i] // 0')" = 1 ] \
        || fail "the $id block did not drop itself for a pickaxe: $drops"
    echo "  block break for $id: $drops" >&2
    tickstamp
    echo "  take-out: tick stamp taken before pickup" >&2
    pickup "$id" 38 64 22 >/dev/null
    held=$(ctl command "data get entity @s SelectedItem" | jq -r '.chat[0] // empty')
    case "$held" in
        *block_entity_data*) ;;
        *) fail "the broken $id carries no block_entity_data: $held" ;;
    esac
    echo "$held"
}

# expect_block_drain ID LABEL NEG_ID: the full drain side for one energy block. Two tick-stamped
# samples of the block's saved Amount bracket the energizer's draw; the fall must equal the usage
# from the game's own info line times the elapsed ticks from the replies. The block is then
# broken, its carried Amount parsed and placed back, and a second, energizer-free network must
# keep the amount (the differential). Every read is a parsed, newest reply — never "no error".
expect_block_drain() { # expect_block_drain ID LABEL NEG_ID
    local id=$1 label=$2 neg_id=$3
    local line line2 stored0 cap usage kind amount reply t1 s1 t2 s2 elapsed fall drain_ticks
    local tw got left take_out tbreak held carried max_fall placed
    local n=120

    # ---- pass 1: controller + cable + energizer + block + soul block ----
    blockdrain_network 1
    ctl command "execute in minecraft:the_end run setblock 38 64 22 $id" >/dev/null
    ctl wait 16 >/dev/null
    got=$(ctl block 38 64 22 | jq -r '.block // empty')
    [ "$got" = "$id" ] || fail "setblock $id at 38,64,22 left '$got'"

    line=$(disk_info 38 64 22)
    echo "  [$label] $id energized setup: $line"
    stored0=$(sed -n 's/.* energy \([^ ;]*\)\/\([^ ;]*\).*/\1/p' <<<"$line" | head -1)
    cap=$(sed -n 's/.* energy \([^ ;]*\)\/\([^ ;]*\).*/\2/p' <<<"$line" | head -1)
    usage=$(sed -n 's/.* usage \([0-9]*\) FE\/t.*/\1/p' <<<"$line" | head -1)
    [ -n "$cap" ] && [ -n "$usage" ] || fail "no energy stored/capacity or usage in the info line: $line"
    case "$stored0:$cap" in
        infinite:infinite) kind=creative ;;
        *:infinite) kind=infinite ;;
        *) kind=finite ;;
    esac
    if [ "$kind" = creative ]; then
        echo "  [$label] $id: creative — full from creation (infinite/infinite); no fresh-reads-0 differential"
    else
        [ "$stored0" = 0 ] || fail "a fresh $id reads $stored0, not 0: $line"
    fi
    case "$kind" in
        creative) amount=1 ;;
        # Unbounded, but the drain runs from the sample to the break: 5,000 at 24 FE/t is
        # empty before the take-out (~210 ticks) and an empty store's item rightly carries
        # nothing. Give it room to survive the window.
        infinite) amount=100000 ;;
        finite)   amount=$((cap / 4)); [ "$amount" -lt 1 ] && amount=1 ;;
    esac

    say "refinedtypes insert 38 64 22 energy $amount"
    ctl wait 6 >/dev/null
    reply=$(blockdrain_reply "Deposited|The network took|network is offline|No Refined Storage")
    echo "  [$label] $id deposit: $reply"
    case "$reply" in
        "Deposited $amount energy"*) ;;
        *) fail "$id did not take the energy $amount: $reply" ;;
    esac

    read -r t1 s1 <<<"$(blockdrain_sample 38 64 22)"
    echo "  [$label] $id sample1: ticks=$t1 Amount=$s1"
    tw=$(ctl wait "$n" | jq -r '.ticks // empty')
    [ -n "$tw" ] || fail "the wait reply carried no tick count after the drain"
    read -r t2 s2 <<<"$(blockdrain_sample 38 64 22)"
    echo "  [$label] $id sample2: ticks=$t2 Amount=$s2 (wait reply ticks=$tw)"
    elapsed=$((t2 - t1))
    [ "$elapsed" -gt 0 ] || fail "the replies report no elapsed ticks for $id: $t1 -> $t2"
    fall=$((s1 - s2))
    echo "  [$label] $id drained: usage=$usage FE/t reply-ticks=$elapsed fall=$fall"

    if [ "$BLOCKDRAIN_NEGATIVE" = 1 ] && [ "$id" = "$neg_id" ]; then
        echo "(blockdrain-negative: asserting $id kept $s1 over $elapsed ticks, which must fail)"
        [ "$fall" = 0 ] || fail "BLOCKDRAIN_NEGATIVE: $id fell by $fall over $elapsed ticks, so the assertion is alive"
        echo "BLOCKDRAIN_NEGATIVE unexpectedly saw $id undrained"
        exit 0
    fi
    if [ "$kind" = creative ]; then
        [ "$fall" -eq 0 ] || fail "the creative $id fell by $fall even though a creative store never decreases"
        echo "  [$label] $id drain proof: creative store stays at $s2 (network usage $usage FE/t, but nothing to draw from it)"
    else
        [ $((fall % usage)) -eq 0 ] || fail "$id fell by $fall FE, not a whole number of $usage FE/t ticks"
        drain_ticks=$((fall / usage))
        [ "$drain_ticks" -ge "$((elapsed - 1))" ] && [ "$drain_ticks" -le "$((elapsed + 1))" ] \
            || fail "$id fell by $fall FE = $drain_ticks ticks of $usage FE/t, but the replies span $elapsed ticks"
        echo "  [$label] $id drain proof: $fall FE = $drain_ticks x $usage FE/t, replies span $elapsed ticks"
    fi

    # The game's own info line must show the draw too, not just the block's saved Amount.
    line2=$(disk_info 38 64 22)
    echo "  [$label] $id after the wait: $line2"
    if [ "$kind" = creative ]; then
        case "$line2" in
            *"energy infinite/infinite"*) ;;
            *) fail "the creative $id's info line is not full after the wait: $line2" ;;
        esac
    else
        left=$(sed -n 's/.* energy \([0-9]*\)\/.*/\1/p' <<<"$line2" | head -1)
        [ -n "$left" ] || fail "no energy amount in the post-drain info line: $line2"
    fi

    # Break -> drop -> pick up -> parse the carried Amount, then place it back. The block is
    # frozen from the break, so the extra fall since sample 2 is bounded by the usage over the
    # reply-reported ticks to the break; placing it back proves the drained value survived.
    take_out=$(blockdrain_take_out "$id") || fail "the take-out step failed for $id"
    tbreak=$(sed -n '1p' <<<"$take_out")
    held=$(sed -n '2p' <<<"$take_out")
    [ -n "$tbreak" ] && [ -n "$held" ] || fail "no tick stamp and held stack for $id: $take_out"
    carried=$(blockdrain_carried <<<"$held")
    [ -n "$carried" ] || fail "the broken $id carries no Amount: $held"
    max_fall=$((usage * (tbreak - t2)))
    [ "$carried" -le "$s2" ] || fail "$id's carried Amount rose after sampling: $carried > $s2"
    [ "$carried" -ge "$((s2 - max_fall))" ] \
        || fail "$id's carried Amount fell from $s2 to $carried, more than $max_fall over the replies' $tbreak-$t2 ticks"
    echo "  [$label] $id carried: $carried (sample2=$s2, ticks to break=$((tbreak - t2)))"
    # Place it back; the drained value must come back with it. The block is on the energized
    # network again from the placement, so it keeps draining during place_item's waits and the
    # data-get (measured 10 ticks at 12 FE/t). Allow 40 ticks' usage below the carried value —
    # still tiny next to even the 64k tier's 16,000 — so the network's own draw is not the
    # assertion; the carry value parsed off the frozen drop above is.
    place_item 38 64 22 "$id"
    placed=$(ctl command "data get block 38 64 22 Amount" | jq -r '.chat[0] // empty' | blockdrain_amount)
    [ -n "$placed" ] || fail "the replaced $id has no saved Amount: $(ctl command "data get block 38 64 22 Amount")"
    [ "$placed" -le "$carried" ] && [ "$placed" -ge "$((carried - usage * 40))" ] \
        || fail "the replaced $id's Amount $placed does not match the carried $carried"
    echo "  [$label] $id replaced: Amount=$placed"

    # ---- pass 2: the same insert with NO energizer — the amount must stay ----
    blockdrain_network 0
    ctl command "execute in minecraft:the_end run setblock 38 64 22 $id" >/dev/null
    ctl wait 16 >/dev/null
    line=$(disk_info 38 64 22)
    echo "  [$label] $id no-energizer setup: $line"
    case "$kind" in
        creative) ;;
        *) [ "$(sed -n 's/.* energy \([^ ;]*\)\/.*/\1/p' <<<"$line" | head -1)" = 0 ] \
            || fail "a fresh $id does not read 0 on the no-energizer network: $line" ;;
    esac
    say "refinedtypes insert 38 64 22 energy $amount"
    ctl wait 6 >/dev/null
    reply=$(blockdrain_reply "Deposited|The network took|network is offline|No Refined Storage")
    echo "  [$label] $id no-energizer deposit: $reply"
    case "$reply" in
        "Deposited $amount energy"*) ;;
        *) fail "$id did not take the deposit on the no-energizer network: $reply" ;;
    esac
    tw2=$(ctl wait "$n" | jq -r '.ticks // empty')
    [ -n "$tw2" ] || fail "the no-energizer wait reply carried no tick count"
    take_out=$(blockdrain_take_out "$id") || fail "the no-energizer take-out step failed for $id"
    held=$(sed -n '2p' <<<"$take_out")
    carried2=$(blockdrain_carried <<<"$held")
    [ -n "$carried2" ] || fail "the $id taken out of the no-energizer network has no Amount: $held"
    case "$kind" in
        creative)
            [ "$carried2" = "$CREATIVE_SENTINEL" ] || fail "the creative $id stopped being full: $carried2"
            echo "  [$label] $id: creative stays full (infinite/infinite) with no energizer" ;;
        *)
            [ "$carried2" = "$amount" ] || fail "the no-energizer $id drained from $amount to $carried2 over $n ticks" ;;
    esac
    echo "  [$label] $id: $kind, inserted=$amount, usage=$usage FE/t, ticks=$elapsed, fell=$fall, no-energizer=$carried2"
}

blockdrain_section() {
    echo "== slice 14 (evidence only): every energy block drains and writes the amount back =="
    local -a ids=()
    local id neg_id="" i
    mapfile -t ids < <(energy_block_ids)
    [ "${#ids[@]}" = 10 ] || fail "found ${#ids[@]} energy storage blocks, expected 10"
    if [ "$BLOCKDRAIN_PROBE" = 1 ]; then
        echo "  (probe: only the first id, ${ids[0]})"
        ids=("${ids[0]}")
    fi
    for id in "${ids[@]}"; do
        case "$id" in
            *creative*) ;;
            *) neg_id=$id; break ;;
        esac
    done
    [ -n "$neg_id" ] || fail "no finite energy block to invert"
    # x=36..40 z=22, inside the arena floor and clear of every other section's cells (the
    # network rebuild sets all five cells to air, so this is safe after the diskdrain leg too).
    for i in "${!ids[@]}"; do
        expect_block_drain "${ids[$i]}" "$((i + 1))/${#ids[@]}" "$neg_id"
    done
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    echo "  all ${#ids[@]} energy blocks' drain-side write-back asserted"
}

# --- top-up slice: one network holding BOTH a storage disk and a storage block ---

# A fresh network at x=32..37 z=24 (inside the arena floor, clear of every other section's
# cells): controller, cable, drive, energy block, energizer, soul block, left to right. The
# energy block sits between the drive and the energizer, so removing the energizer for the
# differential leaves it connected to the controller through the drive.
mixed_network() { # mixed_network WITH_ENERGIZER
    local cell
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    for cell in 32 33 34 35 36 37; do
        ctl command "execute in minecraft:the_end run setblock $cell 64 24 minecraft:air" >/dev/null
    done
    ctl command "execute in minecraft:the_end run setblock 32 64 24 refinedstorage:controller" >/dev/null
    ctl command "execute in minecraft:the_end run setblock 33 64 24 refinedstorage:cable" >/dev/null
    ctl command "execute in minecraft:the_end run setblock 34 64 24 refinedstorage:disk_drive" >/dev/null
    ctl command "execute in minecraft:the_end run setblock 35 64 24 refinedtypes:64k_energy_storage_block" >/dev/null
    if [ "$1" = 1 ]; then
        ctl command "execute in minecraft:the_end run setblock 36 64 24 refinedtypes:network_energizer" >/dev/null
    fi
    ctl command "execute in minecraft:the_end run setblock 37 64 24 refinedtypes:64k_soul_storage_block" >/dev/null
    ctl wait 16 >/dev/null
}

# Give the disk and right-click it into the drive at 34, with the bounded retry the other
# disk legs use (a click lost under load is retried; the proof is that one took it).
mixed_disk_in() { # mixed_disk_in ID
    local id=$1 i
    ctl give "$id" 1 >/dev/null
    ctl wait 4 >/dev/null
    ctl select "$id" >/dev/null
    ctl wait 4 >/dev/null
    ctl command "execute in minecraft:the_end run tp @s 34.5 64 23.5" >/dev/null
    ctl wait 4 >/dev/null
    for i in 1 2 3; do
        ctl interact 34 64 24 >/dev/null
        ctl wait 8 >/dev/null
        if [ "$(count_of "$id")" = 0 ] && \
           slots 34 64 24 | jq -e --arg id "$id" '[.[] | select(.item == $id)] | length == 1' >/dev/null; then
            # The drive click can leave the parent's drive screen open; every later
            # `ctl interact` refuses while a screen is open (disk_into_drive closes it
            # for the same reason).
            ctl close >/dev/null 2>&1 || true
            ctl wait 2 >/dev/null
            return 0
        fi
        ctl select "$id" >/dev/null
        ctl wait 4 >/dev/null
    done
    fail "$id stayed in the hand after the drive clicks: $(ctl inventory | jq -c '[.hotbar[] | select(.item != null)]')"
}

# One tick-stamped read of BOTH storage forms: "<ticks> <block Amount> <disk stored>". The
# drive holds exactly one disk, so the Items read carries exactly one refinedtypes:stored.
mixed_sample() {
    local t b d
    t=$(tickstamp)
    [ -n "$t" ] || fail "the wait reply carried no tick count for the mixed sample"
    b=$(ctl command "data get block 35 64 24 Amount" | jq -r '.chat[0] // empty' | blockdrain_amount)
    d=$(ctl command "data get block 34 64 24 Items" | jq -r '.chat[0] // empty' | drain_stored)
    [ -n "$b" ] || fail "no saved Amount in the energy block at 35,64,24"
    [ -n "$d" ] || fail "no refinedtypes:stored in the drive's Items at 34,64,24"
    echo "$t $b $d"
}

mixed_section() {
    echo "== top-up (evidence only): a storage disk and a storage block share one network =="
    local line reply usage t1 b1 d1 t2 b2 d2 elapsed fall drain_ticks tw
    local t3 b3 d3 t4 b4 d4 keeps

    # ---- the combined network: 64k energy disk (drive) + 64k energy block ----
    mixed_network 1
    mixed_disk_in refinedtypes:64k_energy_storage_disk
    line=$(info 36 64 24)
    echo "  combined setup: $line"
    case "$line" in
        *"online (2 storage, 1 energizer, 1 controller, 1 drive, 0 grid)"*) ;;
        *) fail "the combined network is not online with 2 storage nodes and 1 drive: $line" ;;
    esac
    # The capacity is the disk's tier PLUS the block's: one readout over both forms.
    case "$line" in
        *"energy 0/128000"*) ;;
        *) fail "the combined energy capacity is not 64000+64000: $line" ;;
    esac
    usage=$(sed -n 's/.* usage \([0-9]*\) FE\/t.*/\1/p' <<<"$line" | head -1)
    [ "$usage" = 8 ] || fail "the combined usage is not the energy block's 2 + the soul block's 6 FE/t: $line"

    # ---- one deposit into the combined storage ----
    say "refinedtypes insert 36 64 24 energy 100000"
    ctl wait 6 >/dev/null
    reply=$(blockdrain_reply "Deposited|The network took|network is offline|No Refined Storage")
    echo "  combined deposit: $reply"
    case "$reply" in
        "Deposited 100000 energy"*) ;;
        *) fail "the combined network did not take 100000 energy: $reply" ;;
    esac
    case "$reply" in
        *"holds 100000/128000"*) ;;
        *) fail "the deposit reply does not show both forms' capacity: $reply" ;;
    esac

    # ---- the drain keeps the persisted disk+block sum falling by usage x ticks ----
    read -r t1 b1 d1 <<<"$(mixed_sample)"
    echo "  sample1: ticks=$t1 block=$b1 disk=$d1 sum=$((b1 + d1))"
    tw=$(ctl wait 120 | jq -r '.ticks // empty')
    [ -n "$tw" ] || fail "the wait reply carried no tick count after the combined drain"
    read -r t2 b2 d2 <<<"$(mixed_sample)"
    echo "  sample2: ticks=$t2 block=$b2 disk=$d2 sum=$((b2 + d2)) (wait reply ticks=$tw)"
    elapsed=$((t2 - t1))
    [ "$elapsed" -gt 0 ] || fail "the replies report no elapsed ticks: $t1 -> $t2"
    fall=$(((b1 + d1) - (b2 + d2)))
    echo "  combined drain: usage=$usage FE/t elapsed=$elapsed fall=$fall over disk+block"

    if [ "$MIXED_NEGATIVE" = 1 ]; then
        echo "(mixed-negative: asserting the combined amount did not fall over $elapsed ticks, which must fail)"
        [ "$fall" = 0 ] \
            || fail "MIXED_NEGATIVE: the combined storage fell by $fall over $elapsed ticks, so the assertion is alive"
        echo "MIXED_NEGATIVE unexpectedly saw the combined storage undrained"
        exit 0
    fi

    # Neither form may rise, and the sum's fall is exactly the usage per tick: a lost
    # write-back would leave one form's saved amount high and the sum would fall short.
    [ "$b2" -le "$b1" ] && [ "$d2" -le "$d1" ] \
        || fail "a combined storage rose: block $b1->$b2 disk $d1->$d2"
    [ $((fall % usage)) -eq 0 ] \
        || fail "the combined fall $fall is not a whole number of $usage FE/t ticks"
    # A sample is a tick stamp followed by TWO data-gets (block, disk), so each sample's
    # reads sit a few ticks after its stamp; the same sequence at both ends cancels most of
    # it. Four ticks of slack per end is the honest bound; a lost write-back is off by half
    # the window or more, far outside it.
    drain_ticks=$((fall / usage))
    [ "$drain_ticks" -ge "$((elapsed - 4))" ] && [ "$drain_ticks" -le "$((elapsed + 4))" ] \
        || fail "the combined fall $fall = $drain_ticks ticks of $usage FE/t, but the replies span $elapsed ticks"

    # ---- the differential: no energizer, nothing draws, the sum stays ----
    ctl command "execute in minecraft:the_end run setblock 36 64 24 minecraft:air" >/dev/null
    ctl wait 12 >/dev/null
    read -r t3 b3 d3 <<<"$(mixed_sample)"
    ctl wait 120 >/dev/null
    read -r t4 b4 d4 <<<"$(mixed_sample)"
    keeps=$(((b3 + d3) - (b4 + d4)))
    echo "  no-energizer differential: ticks=$((t4 - t3)) fall=$keeps (block $b3->$b4 disk $d3->$d4)"
    [ "$keeps" = 0 ] || fail "the combined storage fell by $keeps with no energizer"

    echo "  combined disk+block: capacity 128000 = 64000+64000, one shared 100000 deposit, drain $fall FE = $drain_ticks x $usage FE/t over $elapsed ticks, no-energizer fall 0"
}

# The energizer menu's readout on the combined disk+block network: the mixed
# leg proves the summed capacity and the shared deposit through
# /refinedtypes info; this one opens the menu there and reads the same two
# amounts out of its eight data slots. Evidence only - the readout rules are
# menu_slots/unlimbs, shipped in 0.1.4 and unit-covered.
menu_mixed_section() {
    echo "== top-up (evidence only): the Network Energizer's menu readout on the combined disk+block network =="
    local line stored_read cap_read reply shotdir shot gui filled trough

    # An earlier section's container screen (or the drive's, from the disk click) would
    # make `ctl interact` refuse; close whatever is open, if anything is.
    ctl close >/dev/null 2>&1 || true
    ctl wait 2

    # The mixed leg's own network (32 controller .. 37 soul block at z=24), freshly
    # rebuilt: setblock air over every cell first, so no earlier section's block
    # entity survives, then the disk into the parent's drive.
    mixed_network 1
    mixed_disk_in refinedtypes:64k_energy_storage_disk
    expect_info 36 64 24 "online (2 storage, 1 energizer, 1 controller, 1 drive, 0 grid)"
    expect_info 36 64 24 "energy 0/128000"

    reply=$(deposit 36 64 24 energy 100000)
    echo "  combined deposit: $reply"
    case "$reply" in
        *"Deposited 100000 energy"*) ;;
        *) fail "the combined network did not take 100000 energy: $reply" ;;
    esac
    case "$reply" in
        *"holds 100000/128000"*) ;;
        *) fail "the deposit reply does not show both forms' capacity: $reply" ;;
    esac

    # Stance inside the arena: the End floor ends at z=24 (arena fills z -8..24), so the
    # player stands two blocks north of the energizer, not south of it, or it falls.
    ctl command "execute in minecraft:the_end run tp @s 36.5 64 21.5" >/dev/null
    ctl wait 4
    [ "$(ctl screen | jq -r '.screen')" = playing ] \
        || fail "a screen is still open before the energizer interact: $(ctl screen | jq -c '{screen, title}')"
    reply=$(ctl interact 36 64 24) || fail "the energizer interact failed: $(head -c 300 <<<"${reply:-}")"
    ctl wait 4
    [ "$(ctl screen | jq -r '.screen')" = container ] \
        || fail "the mixed-network energizer did not open its menu: $(ctl screen | jq -c '{screen, container}')"

    # The readout: the shared deposit split over both persisted forms (the 8 FE/t
    # drains a little between the insert and this read) over the summed capacity.
    line=$(menu 36 64 24)
    echo "  menu (mixed): $line"
    menu_limbs "$line" || fail "/refinedtypes menu printed no data slots: $line"
    stored_read=$(reassemble "$S0" "$S1" "$S2" "$S3")
    cap_read=$(reassemble "$C0" "$C1" "$C2" "$C3")
    echo "  mixed readout: stored=$stored_read capacity=$cap_read limbs=($S0 $S1 $S2 $S3 | $C0 $C1 $C2 $C3)"

    # The gauge: 100,000 of 128,000 is ~78% of the 16x70 bar.
    gui=$(ctl ui | jq -r '"\(.gui_size[0]) \(.gui_size[1])"')
    shotdir=${SHOT_DIR:-$SCRATCH}
    mkdir -p "$shotdir"
    if [ "$MENU_MIXED_NEGATIVE" = 1 ]; then
        shot=$shotdir/bar-mixed-negative.png
    else
        shot=$shotdir/bar-mixed.png
    fi
    ctl screenshot "$shot" >/dev/null || fail "no screenshot of the mixed-network menu"
    read -r filled trough <<<"$(python3 "$PORT/tools/bar_check.py" "$shot" $gui)" \
        || fail "the mixed-menu screenshot could not be read"
    echo "  bar at $stored_read/$cap_read: $filled of 70 GUI px filled, $trough dark"

    if [ "$MENU_MIXED_NEGATIVE" = 1 ]; then
        echo "(selftest: must fail) menu-mixed-negative: asserting the mixed capacity is not the disk+block 128000"
        [ "$cap_read" -ne 128000 ] \
            || fail "MENU_MIXED_NEGATIVE: the mixed capacity reads 128000 (disk+block), so the assertion that it is not is alive"
        echo "MENU_MIXED_NEGATIVE unexpectedly read a capacity other than 128000"
        exit 0
    fi

    [ "$cap_read" = 128000 ] \
        || fail "the mixed-network capacity is not the disk+block sum 128000: $cap_read ($line)"
    [ "$stored_read" -ge 99000 ] && [ "$stored_read" -le 100000 ] \
        || fail "the mixed-network readout is not the shared 100000 deposit (99,000..100,000, the usage in between): $stored_read ($line)"
    awk -v f="$filled" 'BEGIN { exit !(f >= 51 && f <= 58) }' \
        || fail "the mixed-menu gauge is not ~78% full for $stored_read/$cap_read: $filled px"
    awk -v d="$trough" 'BEGIN { exit !(d >= 12 && d <= 19) }' \
        || fail "the mixed-menu trough is not the rest of the gauge for $stored_read/$cap_read: $trough dark px"
    ctl close >/dev/null
    ctl wait 6
}

# The Network Energizer's own buffer round trip: a mid charge broken onto its
# own item and placed back. Upstream does not carry it (NetworkNodeBlockItem
# has no such contract); this port's storage-form symmetry does (slice 3 gave a
# storage block's amount the same round trip), and the buffer is the
# energizer's storage. Every value is read from a parsed reply: the info line's
# buffer, the drop's `block_entity_data` Buffer, the restored info line and the
# block's saved Buffer; the fresh item is the differential.
buffer_section() {
    echo "== top-up: the Network Energizer's buffer rides on its own item =="
    local x=52 y=64 z=16 cx=50 wx=51 bx=53
    local line before drop held restored saved saved_n fresh shotdir shot cell
    # A fresh cell first: no earlier section's block entity may survive on this network.
    ctl close >/dev/null 2>&1 || true
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    for cell in "$cx" "$wx" "$x" "$bx"; do
        ctl command "execute in minecraft:the_end run setblock $cell $y $z minecraft:air" >/dev/null
    done
    ctl command "execute in minecraft:the_end run setblock $cx $y $z refinedstorage:controller" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $wx $y $z refinedstorage:cable" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $x $y $z refinedtypes:network_energizer" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $bx $y $z refinedtypes:64k_energy_storage_block" >/dev/null
    ctl wait 20
    line=$(info $x $y $z)
    echo "  energizer setup: $line"
    case "$line" in
        *"online (1 storage, 1 energizer, 1 controller, 0 drive, 0 grid)"*) ;;
        *) fail "the energizer network is not online with one storage: $line" ;;
    esac
    case "$line" in
        *"usage 2 FE/t"*) ;;
        *) fail "the energizer network does not cost the 64k block's 2 FE/t: $line" ;;
    esac

    # Drain the buffer at 2 FE/t (the empty 64k block offers nothing): 120 ticks
    # take it from 1000 to ~760, a mid charge no default could explain.
    ctl wait 120
    ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 2)).5" >/dev/null
    ctl wait 6
    line=$(info $x $y $z)
    before=$(buffer_of "$line")
    echo "  buffer before the break: $before/1000 ($line)"
    [ -n "$before" ] || fail "the info line has no energizer buffer: $line"
    [ "$before" -lt 1000 ] && [ "$before" -gt 100 ] \
        || fail "the buffer did not drain to a mid charge: $before/1000"

    # Break it with the tool its tag declares, in survival.
    tool_up
    ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 2)).5" >/dev/null
    ctl wait 6
    local broken
    broken=$(ctl break $x $y $z --timeout 90) || fail "the energizer break failed: $broken"
    echo "  break: $(echo "$broken" | jq -c '{block, drops, picked_up}')"
    [ "$(echo "$broken" | jq -r '.drops["refinedtypes:network_energizer"] // 0')" = 1 ] \
        || fail "the energizer did not drop itself for a pickaxe: $(echo "$broken" | jq -c '.drops')"

    pickup refinedtypes:network_energizer "$x" "$y" "$z"
    held=$(ctl command "data get entity @s SelectedItem")
    echo "  dropped item: $(head -c 400 <<<"$held")"
    case "$held" in
        *block_entity_data*) ;;
        *) fail "the dropped energizer item carries no block_entity_data: $held" ;;
    esac
    case "$held" in
        *refinedtypes:node*) ;;
        *) fail "the dropped energizer item's block_entity_data does not name refinedtypes:node: $held" ;;
    esac
    drop=$(sed -n 's/.*Buffer: \([0-9]*\)L.*/\1/p' <<<"$held" | head -1)
    echo "  carried buffer: $drop (last read before the break: $before)"
    [ -n "$drop" ] || fail "the dropped energizer item carries no Buffer: $held"
    [ "$drop" -le "$before" ] \
        || fail "the carried buffer $drop exceeds the $before read before the break"
    [ "$((before - drop))" -le 240 ] \
        || fail "the carried buffer $drop lost more than the break's ticks from $before"
    [ "$drop" -gt 0 ] || fail "the carried buffer is empty: the drop should be the plain item"

    # That very item back: the block must read the carried buffer again, not the default.
    place_item "$x" "$y" "$z" refinedtypes:network_energizer
    line=$(info $x $y $z)
    echo "  restored: $line"
    restored=$(buffer_of "$line")
    [ -n "$restored" ] || fail "the restored info line has no buffer: $line"
    [ "$restored" -le "$drop" ] && [ "$((drop - restored))" -le 100 ] \
        || fail "the restored buffer $restored is not the carried $drop (within a few ticks of drain)"
    [ "$restored" -lt 1000 ] \
        || fail "the restored buffer reads the default 1000, not the carried $drop"
    saved=$(ctl command "data get block $x $y $z Buffer" | jq -r '.chat[0] // empty')
    echo "  restored saved buffer: $saved"
    saved_n=$(grep -oE '[0-9]+L?$' <<<"$saved" | tr -d L)
    [ -n "$saved_n" ] || fail "the restored block has no saved Buffer: $saved"
    [ "$saved_n" -le "$restored" ] && [ "$((restored - saved_n))" -le 40 ] \
        || fail "the restored block's saved Buffer $saved_n is not the info's $restored"

    # The frame: the energizer back in place on its network (a visual corroboration,
    # no pixel claim - the buffer itself is a payload read through chat).
    ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 2)).5 180 20" >/dev/null
    ctl wait 6
    shotdir=${SHOT_DIR:-$SCRATCH}
    mkdir -p "$shotdir"
    shot=$shotdir/buffer-restored.png
    ctl screenshot "$shot" >/dev/null || fail "no screenshot of the restored energizer"
    echo "  screenshot: $shot sha256 $(sha256sum "$shot" | cut -d' ' -f1)"

    if [ "$BUFFER_CARRY_NEGATIVE" = 1 ]; then
        echo "(selftest: must fail) buffer-carry-negative: asserting the restored energizer reads the default 1000, which must fail"
        [ "$restored" = 1000 ] \
            || fail "BUFFER_CARRY_NEGATIVE: the restored energizer reads $restored/1000, so the assertion is alive"
        echo "BUFFER_CARRY_NEGATIVE unexpectedly saw the default buffer"
        exit 0
    fi

    # The differential: a fresh energizer item places the default full buffer, and
    # with the storage block gone nothing drains it.
    ctl command "execute in minecraft:the_end run setblock $bx $y $z minecraft:air" >/dev/null
    ctl wait 12
    tool_up
    ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 2)).5" >/dev/null
    ctl wait 6
    ctl break $x $y $z --timeout 90 >/dev/null || fail "the restored energizer did not break"
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl wait 4
    ctl give refinedtypes:network_energizer 1
    ctl wait 4
    place_item "$x" "$y" "$z" refinedtypes:network_energizer
    line=$(info $x $y $z)
    fresh=$(buffer_of "$line")
    echo "  fresh energizer: $fresh/1000 ($line)"
    [ "$fresh" = 1000 ] || fail "a fresh energizer did not place the default 1000 FE buffer: $fresh"

    echo "  buffer round trip: $before -> carried $drop -> restored $restored; fresh places 1000"
}

# The buffer carry's two remaining branches: a doctored payload clamps to the
# 1,000 FE buffer, and an empty buffer rides nothing on the drop. The full-buffer
# drop is the differential for the empty one (the same block, the same break
# route: with a buffer the payload is there, at 0 it must be absent). Every
# value is read from a parsed reply; the clamp is also read from the block's
# saved Buffer, not only from the info line.
energizer_clamp_section() {
    echo "== top-up: the energizer carry clamps a doctored payload, and an empty buffer carries nothing =="
    local x=52 y=64 z=18 cx=50 wx=51 sx=53
    local given doctored line saved saved_n held b i shotdir shot cell
    ctl close >/dev/null 2>&1 || true
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    for cell in "$cx" "$wx" "$x" "$sx"; do
        ctl command "execute in minecraft:the_end run setblock $cell $y $z minecraft:air" >/dev/null
    done
    ctl command "execute in minecraft:the_end run setblock $cx $y $z refinedstorage:controller" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $wx $y $z refinedstorage:cable" >/dev/null

    # (1) the clamp: a payload naming 999,999 FE is the storage block's doctored
    # 999,999,999 (slice 3) on the other bounded store; placement clamps it.
    given=$(ctl command "give @s refinedtypes:network_energizer[minecraft:block_entity_data={id:\"refinedtypes:node\",Buffer:999999L}]")
    echo "  doctored give: $(head -c 240 <<<"$given")"
    ctl wait 4
    [ "$(inv_count refinedtypes:network_energizer)" -ge 1 ] \
        || fail "the doctored energizer item did not reach the inventory: $given"
    ctl select refinedtypes:network_energizer >/dev/null
    ctl wait 2
    doctored=$(ctl command "data get entity @s SelectedItem")
    echo "  doctored item: $(head -c 320 <<<"$doctored")"
    case "$doctored" in
        *999999*) ;;
        *) fail "the doctored energizer item does not carry 999999: $doctored" ;;
    esac
    place_item "$x" "$y" "$z" refinedtypes:network_energizer
    ctl wait 10
    line=$(info $x $y $z)
    echo "  clamp readout: $line"
    case "$line" in
        *"energizer 1000/1000"*) ;;
        *) fail "the doctored energizer did not read the full clamped 1000/1000: $line" ;;
    esac
    saved=$(ctl command "data get block $x $y $z Buffer" | jq -r '.chat[0] // empty')
    echo "  clamp saved buffer: $saved"
    saved_n=$(grep -oE '[0-9]+L?$' <<<"$saved" | tr -d L)
    [ -n "$saved_n" ] || fail "the doctored energizer has no saved Buffer: $saved"
    [ "$saved_n" = 1000 ] || fail "the doctored 999999 was not clamped to 1000: $saved_n"

    if [ "$ENERGIZER_CLAMP_NEGATIVE" = 1 ]; then
        echo "(selftest: must fail) energizer-clamp-negative: asserting the doctored energizer reads less than the full 1,000, which must fail"
        [ "$saved_n" != 1000 ] \
            || fail "ENERGIZER_CLAMP_NEGATIVE: the saved Buffer reads 1000, so the assertion is alive"
        echo "ENERGIZER_CLAMP_NEGATIVE unexpectedly read a non-full buffer"
        exit 0
    fi

    # The frame: the clamped energizer in place (a visual corroboration, no pixel
    # claim - both branches are payloads read through chat).
    ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 2)).5 180 20" >/dev/null
    ctl wait 6
    shotdir=${SHOT_DIR:-$SCRATCH}
    mkdir -p "$shotdir"
    shot=$shotdir/energizer-clamp.png
    ctl screenshot "$shot" >/dev/null || fail "no screenshot of the clamped energizer"
    echo "  screenshot: $shot sha256 $(sha256sum "$shot" | cut -d' ' -f1)"

    # (2) the differential for the empty branch: the same block at a FULL buffer
    # carries its Buffer on the drop.
    tool_up
    ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 2)).5" >/dev/null
    ctl wait 6
    ctl break $x $y $z --timeout 90 >/dev/null || fail "the clamped energizer did not break"
    pickup refinedtypes:network_energizer "$x" "$y" "$z"
    held=$(ctl command "data get entity @s SelectedItem")
    echo "  drop at a full buffer: $(head -c 320 <<<"$held")"
    case "$held" in
        *block_entity_data*) ;;
        *) fail "the non-empty energizer's drop carries no block_entity_data: $held" ;;
    esac
    case "$held" in
        *Buffer*) ;;
        *) fail "the non-empty energizer's drop carries no Buffer: $held" ;;
    esac

    # (3) the empty branch: place it back, drain the buffer to 0 (an infinite
    # energy block costs 18 FE/t), break it, and the drop is the plain item.
    place_item "$x" "$y" "$z" refinedtypes:network_energizer
    ctl command "execute in minecraft:the_end run setblock $sx $y $z refinedtypes:infinite_energy_storage_block" >/dev/null
    ctl wait 4
    b=""
    for i in $(seq 1 40); do
        ctl wait 10
        line=$(info $x $y $z)
        b=$(buffer_of "$line")
        [ -n "$b" ] || fail "the info line has no energizer buffer: $line"
        if [ "$b" = 0 ]; then break; fi
    done
    echo "  buffer after the drain: $b/1000 ($line)"
    [ "$b" = 0 ] || fail "the buffer did not drain to 0 in 400 ticks: $b/1000"
    tool_up
    ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 2)).5" >/dev/null
    ctl wait 6
    ctl break $x $y $z --timeout 90 >/dev/null || fail "the empty energizer did not break"
    pickup refinedtypes:network_energizer "$x" "$y" "$z"
    held=$(ctl command "data get entity @s SelectedItem")
    echo "  drop at an empty buffer: $(head -c 320 <<<"$held")"
    case "$held" in
        *block_entity_data*) fail "the empty energizer's drop still carries block_entity_data: $held" ;;
    esac
    case "$held" in
        *Buffer*) fail "the empty energizer's drop still names a Buffer: $held" ;;
    esac

    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $sx $y $z minecraft:air" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl wait 4
}

# The energizer payload's integer types: placement reads any integer tag
# (`saved_value` in `EnergizerItem`), so the tick's own load must read them too -
# an Int 500 Buffer places 500 and the first tick may not reset it to the
# default 1,000. The info line and the block's saved tag are two readers of the
# same payload and must agree on the value. One fresh network with no storage
# blocks, so the usage is 0 and nothing drains the buffer.
energizer_type_section() {
    echo "== top-up: the energizer payload's integer types =="
    local x=52 y=64 z=20 cx=50 wx=51
    local given held line buffer saved saved_n cell shotdir shot
    ctl close >/dev/null 2>&1 || true
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    for cell in "$cx" "$wx" "$x"; do
        ctl command "execute in minecraft:the_end run setblock $cell $y $z minecraft:air" >/dev/null
    done
    ctl command "execute in minecraft:the_end run setblock $cx $y $z refinedstorage:controller" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $wx $y $z refinedstorage:cable" >/dev/null
    ctl wait 16

    # An `Int` Buffer: SNBT 500 without the L suffix is an Int, the type a player writes.
    given=$(ctl command "give @s refinedtypes:network_energizer[minecraft:block_entity_data={id:\"refinedtypes:node\",Buffer:500}]")
    echo "  Int give: $(head -c 240 <<<"$given")"
    ctl wait 4
    [ "$(inv_count refinedtypes:network_energizer)" -ge 1 ] \
        || fail "the Int-payload energizer item did not reach the inventory: $given"
    ctl select refinedtypes:network_energizer >/dev/null
    ctl wait 2
    held=$(ctl command "data get entity @s SelectedItem")
    echo "  Int item: $(head -c 320 <<<"$held")"
    case "$held" in
        *"Buffer: 500"*) ;;
        *) fail "the held item does not carry Buffer 500: $held" ;;
    esac
    case "$held" in
        *"Buffer: 500L"*) fail "the held payload is a Long, not the Int this leg is for: $held" ;;
    esac
    place_item "$x" "$y" "$z" refinedtypes:network_energizer
    # Several ticks: the energizer loads its payload every tick and saves it back.
    ctl wait 10
    line=$(info $x $y $z)
    echo "  Int readout: $line"
    buffer=$(buffer_of "$line")
    [ -n "$buffer" ] || fail "the info line has no energizer buffer: $line"
    [ "$buffer" = 500 ] \
        || fail "the Int Buffer 500 reads $buffer: the tick loads a different payload than placement"
    saved=$(ctl command "data get block $x $y $z Buffer" | jq -r '.chat[0] // empty')
    echo "  Int saved buffer: $saved"
    saved_n=$(nbt_number "$saved")
    [ -n "$saved_n" ] || fail "the placed energizer has no saved Buffer: $saved"
    [ "$saved_n" = "$buffer" ] \
        || fail "the info line reads $buffer while the block holds $saved_n: the two readers disagree"

    if [ "$ENERGIZER_TYPE_NEGATIVE" = 1 ]; then
        echo "(selftest: must fail) energizer-type-negative: asserting the Int Buffer did not restore, which must fail"
        [ "$buffer" != 500 ] \
            || fail "ENERGIZER_TYPE_NEGATIVE: the Int Buffer restored 500, so the assertion is alive"
        echo "ENERGIZER_TYPE_NEGATIVE unexpectedly saw no restore"
        exit 0
    fi

    # The frame: the energizer placed from the Int payload (a visual corroboration,
    # no pixel claim - the buffer is a payload read through chat).
    ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 2)).5 180 20" >/dev/null
    ctl wait 6
    shotdir=${SHOT_DIR:-$SCRATCH}
    mkdir -p "$shotdir"
    shot=$shotdir/energizer-type.png
    ctl screenshot "$shot" >/dev/null || fail "no screenshot of the Int-payload energizer"
    echo "  screenshot: $shot sha256 $(sha256sum "$shot" | cut -d' ' -f1)"

    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $x $y $z minecraft:air" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl wait 4
}

# The energizer's drained buffer: does the network refill it? The empty 64k block
# costs 2 FE/t, so the buffer drains to a mid charge; with the block removed the
# usage is 0 and the buffer is frozen for a stable read. The block comes back
# carrying its whole 64k: the storage covers the usage, and after 100 ticks the
# buffer must read exactly the drained value - the load-time kick-start it was,
# not a cache of the network's energy. The negative asserts the rise that would
# mean a refill and must fail.
buffer_refill_section() {
    echo "== top-up: the energizer's drained buffer is not refilled from the network =="
    local x=52 y=64 z=0 cx=50 wx=51 bx=53
    local line before after energy saved held shotdir shot
    ctl close >/dev/null 2>&1 || true
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    # A fresh row: no earlier section's blocks or block entities may survive beside
    # this network (53 would touch the slice-3 network's cells at 54..56).
    ctl command "execute in minecraft:the_end run fill 49 64 0 57 64 0 minecraft:air" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $cx $y $z refinedstorage:controller" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $wx $y $z refinedstorage:cable" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $x $y $z refinedtypes:network_energizer" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $bx $y $z refinedtypes:64k_energy_storage_block" >/dev/null
    ctl wait 20
    line=$(info $x $y $z)
    echo "  setup: $line"
    case "$line" in
        *"online (1 storage, 1 energizer, 1 controller, 0 drive, 0 grid)"*) ;;
        *) fail "the refill network is not online with one storage: $line" ;;
    esac
    case "$line" in
        *"usage 2 FE/t"*) ;;
        *) fail "the refill network does not cost the 64k block's 2 FE/t: $line" ;;
    esac

    # The empty block offers nothing, so the buffer pays the 2 FE/t: 120 ticks take
    # it from 1000 to a mid charge no default could explain.
    ctl wait 120
    # Remove the block: the usage is 0 now, so the buffer is frozen and this read is
    # the stable value the restore below is compared against.
    ctl command "execute in minecraft:the_end run setblock $bx $y $z minecraft:air" >/dev/null
    ctl wait 8
    line=$(info $x $y $z)
    before=$(buffer_of "$line")
    echo "  buffer at mid charge (block removed): $before/1000 ($line)"
    [ -n "$before" ] || fail "the info line has no energizer buffer: $line"
    [ "$before" -lt 900 ] && [ "$before" -gt 100 ] \
        || fail "the buffer did not drain to a mid charge: $before/1000"

    # The block back carrying its whole 64k (the placement Part restores it): the
    # network's storage now covers the usage.
    ctl command "clear @s" >/dev/null
    ctl wait 4
    held=$(ctl command "give @s refinedtypes:64k_energy_storage_block[minecraft:block_entity_data={id:\"refinedtypes:node\",Amount:64000L}]")
    echo "  give: $(head -c 240 <<<"$held")"
    ctl wait 4
    [ "$(inv_count refinedtypes:64k_energy_storage_block)" -ge 1 ] \
        || fail "the 64k block item did not reach the inventory: $held"
    ctl select refinedtypes:64k_energy_storage_block >/dev/null
    ctl wait 2
    held=$(ctl command "data get entity @s SelectedItem")
    echo "  item: $(head -c 320 <<<"$held")"
    case "$held" in
        *"Amount: 64000L"*) ;;
        *) fail "the held block item does not carry Amount 64000L: $held" ;;
    esac
    place_item "$bx" "$y" "$z" refinedtypes:64k_energy_storage_block
    ctl wait 100

    line=$(info $x $y $z)
    after=$(buffer_of "$line")
    echo "  buffer after 100 ticks with the 64k block back: $after/1000 ($line)"
    [ -n "$after" ] || fail "the info line has no energizer buffer after the restore: $line"
    energy=$(sed -n 's/.* energy \([0-9]*\)\/64000;.*/\1/p' <<<"$line" | head -1)
    echo "  energy at the read: ${energy:-?}/64000"
    [ -n "$energy" ] && [ "$energy" -gt 60000 ] \
        || fail "the network's energy is not covered by the 64k block: $line"
    case "$line" in
        *" active"*) ;;
        *) fail "the energizer is not active while the 64k block covers the usage: $line" ;;
    esac
    saved=$(ctl command "data get block $bx $y $z Amount" | jq -r '.chat[0] // empty')
    echo "  block at the read: $saved"
    case "$saved" in
        *[0-9]*) ;;
        *) fail "the placed 64k block holds no saved Amount: $saved" ;;
    esac

    # The frame: the energizer with the block back on its network (a visual
    # corroboration, no pixel claim - the buffer is a payload read through chat).
    ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 2)).5 180 20" >/dev/null
    ctl wait 6
    shotdir=${SHOT_DIR:-$SCRATCH}
    mkdir -p "$shotdir"
    shot=$shotdir/buffer-refill.png
    ctl screenshot "$shot" >/dev/null || fail "no screenshot of the energizer after the refill question"
    echo "  screenshot: $shot sha256 $(sha256sum "$shot" | cut -d' ' -f1)"

    if [ "$BUFFER_REFILL_NEGATIVE" = 1 ]; then
        echo "(selftest: must fail) buffer-refill-negative: asserting the buffer rose when the network came back"
        [ "$after" -gt "$before" ] \
            || fail "BUFFER_REFILL_NEGATIVE: the buffer did not rise from $before (reads $after), so the assertion is alive"
        echo "BUFFER_REFILL_NEGATIVE unexpectedly saw a refill"
        exit 0
    fi

    # No refill and no further drain: the buffer is the value read with the block
    # removed, one tick of placement slack at most (2 FE/t).
    [ "$after" -le "$before" ] \
        || fail "the buffer rose from $before to $after: the network refilled it"
    [ "$((before - after))" -le 20 ] \
        || fail "the buffer fell from $before to $after more than the placement's ticks"

    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run fill 49 64 0 57 64 0 minecraft:air" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl wait 4
}

# --- top-up slice: the energizer's storage/buffer split in game ---

# The saved NBT number of one block-entity key ("... has the following block data: 684L"
# -> 684), read through the same `nbt_number` the payload sections use.
saved_number() { # saved_number X Y Z KEY
    local line
    line=$(ctl command "data get block $1 $2 $3 $4" | jq -r '.chat[0] // empty')
    [ -z "$line" ] || nbt_number "$line"
}

# The storage block's saved Amount: 0 when the block entity holds no Amount key - an
# empty store and a zero amount are the same state (slice 3's deviation 2), and a
# non-ticking block entity only saves when its store changes - a number when it does,
# and a hard failure when there is no block entity at all (a wrong position must never
# read as 0).
saved_amount_or_zero() { # saved_amount_or_zero X Y Z
    local line n
    line=$(ctl command "data get block $1 $2 $3 Amount" | jq -r '.chat[0] // empty')
    case "$line" in
        *"Found no elements matching"*) echo 0 ;;
        *"not a block entity"*) fail "no block entity at $1,$2,$3: $line" ;;
        *)
            n=$(nbt_number "$line")
            [ -n "$n" ] || fail "the Amount reply at $1,$2,$3 did not parse: $line"
            echo "$n"
            ;;
    esac
}

# One tick-stamped sample of the energizer's saved Buffer and the block's saved Amount:
# "<ticks> <buffer> <amount>". The stamp and the two reads are separate ctl round trips,
# so the reads sit within a tick of the stamp; the section's span arithmetic carries that
# one-tick slack explicitly, and the parity assertion does not need it.
buffer_split_sample() { # buffer_split_sample X Y Z BX
    local t b a
    t=$(tickstamp)
    [ -n "$t" ] || fail "the wait reply carried no tick count for the split sample"
    b=$(saved_number "$1" "$2" "$3" Buffer)
    a=$(saved_amount_or_zero "$4" "$2" "$3")
    [ -n "$b" ] || fail "the energizer saved no Buffer at $1,$2,$3"
    [ -n "$a" ] || fail "the 64k block saved no Amount at $4,$2,$3"
    echo "$t $b $a"
}

# The split: with one 64k block the usage is 2 FE/t, so the tick that finds 1 FE in the
# network's storage takes 1 from the storage and 1 from the buffer - the buffer turns ODD,
# which a buffer-first or storage-blind draw (always 2) never does. A larger second insert
# then shows the buffer unmoved while the storage covers the usage.
buffer_split_section() {
    echo "== top-up: the energizer draws the network's storage first, its buffer for the shortfall =="
    local x=52 y=64 z=0 cx=50 wx=51 bx=53
    local line reply t0 b0 a0 t1 b1 a1 t2 b2 a2 t3 b3 a3 elapsed fall drain_ticks info_buffer
    local shotdir shot
    ctl close >/dev/null 2>&1 || true
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    # A fresh row: no earlier section's blocks or block entities may survive beside
    # this network (53 would touch the slice-3 network's cells at 54..56).
    ctl command "execute in minecraft:the_end run fill 49 64 0 57 64 0 minecraft:air" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $cx $y $z refinedstorage:controller" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $wx $y $z refinedstorage:cable" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $x $y $z refinedtypes:network_energizer" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $bx $y $z refinedtypes:64k_energy_storage_block" >/dev/null
    ctl wait 20
    line=$(info $x $y $z)
    echo "  setup: $line"
    case "$line" in
        *"online (1 storage, 1 energizer, 1 controller, 0 drive, 0 grid)"*) ;;
        *) fail "the split network is not online with one storage: $line" ;;
    esac
    case "$line" in
        *"usage 2 FE/t"*) ;;
        *) fail "the split network does not cost the 64k block's 2 FE/t: $line" ;;
    esac

    # Sample 0, before the insert: the buffer is even (a fresh 1,000, and the empty block
    # only ever takes 2 a tick) and the storage is empty.
    read -r t0 b0 a0 <<<"$(buffer_split_sample $x $y $z $bx)"
    [ -n "$t0" ] && [ -n "$b0" ] && [ -n "$a0" ] || fail "the before-insert sample is incomplete: $t0 $b0 $a0"
    echo "  before the insert: ticks=$t0 Buffer=$b0 Amount=$a0"
    [ "$((b0 % 2))" -eq 0 ] || fail "the buffer is not even before any storage tick: $b0"
    [ "$a0" = 0 ] || fail "the fresh block already holds $a0 FE"

    # The exact 1 FE: the first tick that sees it takes 1 from the storage and 1 from the
    # buffer, so the buffer turns odd and the block empties.
    say "refinedtypes insert $x $y $z energy 1"
    ctl wait 4 >/dev/null
    reply=$(last_reply)
    echo "  insert 1: $reply"
    case "$reply" in
        "Deposited 1 energy"*) ;;
        *) fail "the network did not take the 1 FE: $reply" ;;
    esac
    ctl wait 6
    read -r t1 b1 a1 <<<"$(buffer_split_sample $x $y $z $bx)"
    [ -n "$t1" ] && [ -n "$b1" ] && [ -n "$a1" ] || fail "the after-insert sample is incomplete: $t1 $b1 $a1"
    echo "  after the insert: ticks=$t1 Buffer=$b1 Amount=$a1"
    [ "$a1" = 0 ] || fail "the block still reads $a1 FE: the 1 FE was not taken from the storage"
    elapsed=$((t1 - t0))
    [ "$elapsed" -gt 0 ] || fail "the replies report no elapsed ticks: $t0 -> $t1"
    fall=$((b0 - b1))
    echo "  the split: 2 FE/t over a $elapsed-tick span, the buffer fell $fall (odd = one 1-FE tick)"

    if [ "$BUFFER_SPLIT_NEGATIVE" = 1 ]; then
        echo "(selftest: must fail) buffer-split-negative: asserting the buffer fell a whole number of usage ticks (the storage covered nothing)"
        [ "$((fall % 2))" -eq 0 ] \
            || fail "BUFFER_SPLIT_NEGATIVE: the buffer fell $fall (odd), so one tick drew 1 FE from the storage and 1 from the buffer, so the assertion is alive"
        echo "BUFFER_SPLIT_NEGATIVE unexpectedly saw no storage draw"
        exit 0
    fi

    # The storage-first arithmetic: the fall is usage x ticks - 1, the odd tick being the
    # one the storage covered. The reads and stamps are separate round trips (one tick of
    # slack, the same measured offset the drain sections carry), so the ticks the fall
    # implies must sit within one of the span the replies measured - and the fall can
    # never be the even usage x ticks.
    [ "$((fall % 2))" -eq 1 ] || fail "the buffer fell $fall, an even number: no tick drew 1 FE from the storage"
    drain_ticks=$(((fall + 1) / 2))
    [ "$drain_ticks" -ge "$((elapsed - 1))" ] && [ "$drain_ticks" -le "$((elapsed + 1))" ] \
        || fail "the buffer fell $fall = 2 x $drain_ticks - 1, but the replies span $elapsed ticks"
    [ "$fall" -ne "$((2 * elapsed))" ] \
        || fail "the buffer fell exactly 2 x $elapsed: the storage covered nothing"
    info_buffer=$(buffer_of "$(info $x $y $z)")
    echo "  the info line's energizer buffer: $info_buffer (saved $b1)"
    [ -n "$info_buffer" ] && [ "$info_buffer" = "$b1" ] \
        || fail "the info line's buffer '$info_buffer' and the saved $b1 disagree"

    # A second insert far larger than the usage: while the block still holds energy the buffer
    # must not move at all - the storage is drawn first. 2000 FE is 1000 ticks of coverage, so
    # the ~10-tick ctl round trips between the two samples cannot empty it.
    say "refinedtypes insert $x $y $z energy 2000"
    ctl wait 4 >/dev/null
    reply=$(last_reply)
    echo "  insert 2000: $reply"
    case "$reply" in
        "Deposited 2000 energy"*) ;;
        *) fail "the network did not take the 2000 FE: $reply" ;;
    esac
    read -r t2 b2 a2 <<<"$(buffer_split_sample $x $y $z $bx)"
    [ -n "$t2" ] && [ -n "$b2" ] && [ -n "$a2" ] || fail "the charged-storage sample is incomplete: $t2 $b2 $a2"
    echo "  storage charged: ticks=$t2 Buffer=$b2 Amount=$a2"
    [ "$a2" -gt 4 ] || fail "the block did not keep the 2000 FE: $a2"
    ctl wait 6
    read -r t3 b3 a3 <<<"$(buffer_split_sample $x $y $z $bx)"
    [ -n "$t3" ] && [ -n "$b3" ] && [ -n "$a3" ] || fail "the second charged-storage sample is incomplete: $t3 $b3 $a3"
    echo "  after 6 ticks: ticks=$t3 Buffer=$b3 Amount=$a3"
    [ "$a3" -gt 0 ] || fail "the storage emptied before the buffer check: $a3"
    [ "$b3" = "$b2" ] \
        || fail "the buffer moved from $b2 to $b3 while the storage covered the usage"

    # The frame: the network the split was read on (a visual corroboration, no pixel
    # claim - the buffer is a payload read through chat).
    ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 2)).5 180 20" >/dev/null
    ctl wait 6
    shotdir=${SHOT_DIR:-$SCRATCH}
    mkdir -p "$shotdir"
    shot=$shotdir/buffer-split.png
    ctl screenshot "$shot" >/dev/null || fail "no screenshot of the energizer after the split"
    echo "  screenshot: $shot sha256 $(sha256sum "$shot" | cut -d' ' -f1)"

    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run fill 49 64 0 57 64 0 minecraft:air" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl wait 4
}

# The payload reader's other integer branches: an `Int` Amount restores, and a
# negative one restores nothing. `saved_value` reads Long/Int/Byte and refuses a
# negative (`u64::try_from`), unit-covered only; this leg proves both branches in
# game through a placed block's readout and saved tag. Two fresh one-block
# networks with no energizer, so nothing drains and the reads are exact.
# An NBT integer's text form ("5000", "64b", "-5L") as a plain number.
nbt_number() { grep -oE -- '-?[0-9]+[Lsb]?$' <<<"$1" | tr -d Lsb; }

payload_section() {
    echo "== top-up: the payload reader's type matrix (Int and Byte restore, negative and String refused) =="
    local y=64 z=14
    local x=38 cx=36 wx=37 x2=42 cx2=40 wx2=41
    local given held line saved saved_n cell shotdir shot
    ctl close >/dev/null 2>&1 || true
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    for cell in "$cx" "$wx" "$x" "$cx2" "$wx2" "$x2"; do
        ctl command "execute in minecraft:the_end run setblock $cell $y $z minecraft:air" >/dev/null
    done
    ctl command "execute in minecraft:the_end run setblock $cx $y $z refinedstorage:controller" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $wx $y $z refinedstorage:cable" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $cx2 $y $z refinedstorage:controller" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $wx2 $y $z refinedstorage:cable" >/dev/null
    ctl wait 16

    # (1) an `Int` tag restores: `Amount:5000` (no L) is an Int, not our own Long,
    # and the placed 256k block must read it as 5,000 of its 256,000.
    given=$(ctl command "give @s refinedtypes:256k_energy_storage_block[minecraft:block_entity_data={id:\"refinedtypes:node\",Amount:5000}]")
    echo "  Int give: $(head -c 240 <<<"$given")"
    ctl wait 4
    [ "$(inv_count refinedtypes:256k_energy_storage_block)" -ge 1 ] \
        || fail "the Int-payload block item did not reach the inventory: $given"
    ctl select refinedtypes:256k_energy_storage_block >/dev/null
    ctl wait 2
    held=$(ctl command "data get entity @s SelectedItem")
    echo "  Int item: $(head -c 320 <<<"$held")"
    case "$held" in
        *"Amount: 5000"*) ;;
        *) fail "the held item does not carry Amount 5000: $held" ;;
    esac
    case "$held" in
        *"Amount: 5000L"*) fail "the held payload is a Long, not the Int this leg is for: $held" ;;
    esac
    place_item "$x" "$y" "$z" refinedtypes:256k_energy_storage_block
    ctl wait 8
    line=$(info $cx $y $z)
    echo "  Int readout: $line"
    case "$line" in
        *"energy 5000/256000"*) ;;
        *) fail "the Int payload did not restore 5000/256000: $line" ;;
    esac
    saved=$(ctl command "data get block $x $y $z Amount" | jq -r '.chat[0] // empty')
    echo "  Int saved amount: $saved"
    saved_n=$(nbt_number "$saved")
    [ -n "$saved_n" ] || fail "the restored block has no saved Amount: $saved"
    [ "$saved_n" = 5000 ] || fail "the restored block's saved Amount is not 5000: $saved"

    if [ "$PAYLOAD_TYPE_NEGATIVE" = 1 ]; then
        echo "(selftest: must fail) payload-type-negative: asserting the Int payload did not restore, which must fail"
        [ "$saved_n" != 5000 ] \
            || fail "PAYLOAD_TYPE_NEGATIVE: the Int payload restored 5000, so the assertion is alive"
        echo "PAYLOAD_TYPE_NEGATIVE unexpectedly saw no restore"
        exit 0
    fi

    # The frame: the block the Int payload placed (a visual corroboration, no pixel
    # claim - the payload is read through chat).
    ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 2)).5 180 20" >/dev/null
    ctl wait 6
    shotdir=${SHOT_DIR:-$SCRATCH}
    mkdir -p "$shotdir"
    shot=$shotdir/payload-int.png
    ctl screenshot "$shot" >/dev/null || fail "no screenshot of the Int-payload block"
    echo "  screenshot: $shot sha256 $(sha256sum "$shot" | cut -d' ' -f1)"

    # (2) a negative tag restores nothing: `-5L` is refused by the reader, so the
    # block places empty on its fresh network.
    ctl command "clear @s" >/dev/null
    ctl wait 4
    given=$(ctl command "give @s refinedtypes:256k_energy_storage_block[minecraft:block_entity_data={id:\"refinedtypes:node\",Amount:-5L}]")
    echo "  negative give: $(head -c 240 <<<"$given")"
    ctl wait 4
    [ "$(inv_count refinedtypes:256k_energy_storage_block)" -ge 1 ] \
        || fail "the negative-payload block item did not reach the inventory: $given"
    ctl select refinedtypes:256k_energy_storage_block >/dev/null
    ctl wait 2
    held=$(ctl command "data get entity @s SelectedItem")
    echo "  negative item: $(head -c 320 <<<"$held")"
    case "$held" in
        *"Amount: -5L"*) ;;
        *) fail "the held item does not carry Amount -5L: $held" ;;
    esac
    place_item "$x2" "$y" "$z" refinedtypes:256k_energy_storage_block
    ctl wait 8
    line=$(info $cx2 $y $z)
    echo "  negative readout: $line"
    case "$line" in
        *"energy 0/256000"*) ;;
        *) fail "the negative payload restored something: $line" ;;
    esac
    saved=$(ctl command "data get block $x2 $y $z Amount" | jq -r '.chat[0] // empty')
    echo "  negative saved amount (the engine's verbatim merge): $saved"
    # Not asserted absent: at this pin the engine merges the item's payload into the
    # block entity verbatim, so the raw `-5L` can sit in the saved data. The port's
    # reader refuses it (`u64::try_from`), which the 0/256000 readout above proves,
    # and the drop path reads it through the same reader. Recorded in notes.md.
    case "$saved" in
        *"block data: "[1-9]*) fail "the negative payload left a positive saved Amount: $saved" ;;
    esac

    # (3) a `Byte` tag restores too: `Amount:64b` is the smallest integer a player may
    # write, and the reader accepts every integer type (`u64::try_from(i8)`).
    ctl command "execute in minecraft:the_end run setblock $x $y $z minecraft:air" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl wait 6
    given=$(ctl command "give @s refinedtypes:256k_energy_storage_block[minecraft:block_entity_data={id:\"refinedtypes:node\",Amount:64b}]")
    echo "  Byte give: $(head -c 240 <<<"$given")"
    ctl wait 4
    [ "$(inv_count refinedtypes:256k_energy_storage_block)" -ge 1 ] \
        || fail "the Byte-payload block item did not reach the inventory: $given"
    ctl select refinedtypes:256k_energy_storage_block >/dev/null
    ctl wait 2
    held=$(ctl command "data get entity @s SelectedItem")
    echo "  Byte item: $(head -c 320 <<<"$held")"
    case "$held" in
        *"Amount: 64b"*) ;;
        *) fail "the held item does not carry the Byte Amount 64b: $held" ;;
    esac
    place_item "$x" "$y" "$z" refinedtypes:256k_energy_storage_block
    ctl wait 8
    line=$(info $cx $y $z)
    echo "  Byte readout: $line"
    case "$line" in
        *"energy 64/256000"*) ;;
        *) fail "the Byte payload did not restore 64/256000: $line" ;;
    esac
    saved=$(ctl command "data get block $x $y $z Amount" | jq -r '.chat[0] // empty')
    echo "  Byte saved amount: $saved"
    saved_n=$(nbt_number "$saved")
    [ -n "$saved_n" ] || fail "the Byte-restored block has no saved Amount: $saved"
    [ "$saved_n" = 64 ] || fail "the Byte-restored block's saved Amount is not 64: $saved"

    if [ "$PAYLOAD_BYTE_NEGATIVE" = 1 ]; then
        echo "(selftest: must fail) payload-byte-negative: asserting the Byte payload did not restore, which must fail"
        [ "$saved_n" != 64 ] \
            || fail "PAYLOAD_BYTE_NEGATIVE: the Byte payload restored 64, so the assertion is alive"
        echo "PAYLOAD_BYTE_NEGATIVE unexpectedly saw no restore"
        exit 0
    fi

    # The frame: the block the Byte payload placed (visual corroboration, no pixel claim).
    ctl command "execute in minecraft:the_end run tp @s $x.5 $y $((z + 2)).5 180 20" >/dev/null
    ctl wait 6
    shot=$shotdir/payload-byte.png
    ctl screenshot "$shot" >/dev/null || fail "no screenshot of the Byte-payload block"
    echo "  screenshot: $shot sha256 $(sha256sum "$shot" | cut -d' ' -f1)"

    # (4) the negative block's own drop carries nothing: the drop path reads the same
    # refused value (`u64::try_from(-5)`), so `carried` answers None and the item is plain.
    tool_up
    ctl command "execute in minecraft:the_end run tp @s $x2.5 $y $((z + 1)).5" >/dev/null
    ctl wait 6
    BROKEN=$(ctl break $x2 $y $z --timeout 90) || fail "the negative block's break failed: $BROKEN"
    echo "  negative block break: $(echo "$BROKEN" | jq -c '{block, drops, picked_up}')"
    [ "$(echo "$BROKEN" | jq -r '.drops["refinedtypes:256k_energy_storage_block"] // 0')" = 1 ] \
        || fail "the negative block did not drop itself: $(echo "$BROKEN" | jq -c '.drops')"
    pickup refinedtypes:256k_energy_storage_block "$x2" "$y" "$z"
    HELD=$(ctl command "data get entity @s SelectedItem")
    echo "  negative dropped item: $(head -c 400 <<<"$HELD")"
    case "$HELD" in
        *Amount*) fail "the negative block's drop carries an Amount: $HELD" ;;
    esac
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl wait 4

    # (5) a wrong type is refused: `Amount:"5"` is a String, which the reader does not
    # read, so the block places empty on its fresh network.
    given=$(ctl command "give @s refinedtypes:256k_energy_storage_block[minecraft:block_entity_data={id:\"refinedtypes:node\",Amount:\"5\"}]")
    echo "  String give: $(head -c 240 <<<"$given")"
    ctl wait 4
    [ "$(inv_count refinedtypes:256k_energy_storage_block)" -ge 1 ] \
        || fail "the String-payload block item did not reach the inventory: $given"
    ctl select refinedtypes:256k_energy_storage_block >/dev/null
    ctl wait 2
    held=$(ctl command "data get entity @s SelectedItem")
    echo "  String item: $(head -c 320 <<<"$held")"
    # The reply is JSON, so the item's own quotes are escaped in it: read the chat
    # text back with jq before matching the String tag.
    printf '%s' "$held" | jq -r '.chat[0] // empty' | grep -qF 'Amount: "5"' \
        || fail "the held item does not carry the String Amount \"5\": $held"
    place_item "$x2" "$y" "$z" refinedtypes:256k_energy_storage_block
    ctl wait 8
    line=$(info $cx2 $y $z)
    echo "  String readout: $line"
    case "$line" in
        *"energy 0/256000"*) ;;
        *) fail "the String payload restored something: $line" ;;
    esac
    saved=$(ctl command "data get block $x2 $y $z Amount" | jq -r '.chat[0] // empty')
    echo "  String saved amount (the engine's verbatim merge): $saved"
    # As with the negative tag: the engine merges the item payload verbatim, so the raw
    # String can sit in the saved data; the reader refuses it (the readout above), and no
    # positive amount is written.
    case "$saved" in
        *"block data: "[1-9]*) fail "the String payload left a positive saved Amount: $saved" ;;
    esac

    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl wait 4
}

# expect_tag TAG MEMBER KEEP_A KEEP_B KEEP_C: clear #refinedtypes:TAG and assert the
# member is gone while the three other items remain. A tag that did not load makes
# `/clear` name no items and consume nothing, so the reply and the parsed inventory
# counts are both asserted — a silent load failure cannot pass the positive leg.
expect_tag() {
    local tag=$1 member=$2 keep_a=$3 keep_b=$4 keep_c=$5 reply chat counts got keep item
    # A fresh setup per tag: an earlier clear legitimately removed an earlier member, so
    # every assertion starts with one disk of each family and the part in the inventory.
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl command "execute in minecraft:the_end run tp @s 40.5 64 3.5" >/dev/null
    ctl wait 4
    ctl give "$member" 1
    ctl give "$keep_a" 1
    ctl give "$keep_b" 1
    ctl give "$keep_c" 1
    ctl wait 4
    echo "  setup for #refinedtypes:$tag: $(ctl inventory | jq -c '.counts')"
    for item in "$member" "$keep_a" "$keep_b" "$keep_c"; do
        [ "$(inv_count "$item")" = 1 ] \
            || fail "the setup did not give $item once: $(ctl inventory | jq -c '.counts')"
    done
    reply=$(ctl command "clear @s #refinedtypes:$tag")
    chat=$(echo "$reply" | jq -r '.chat // [] | join(" ")')
    echo "  clear #refinedtypes:$tag: $(echo "$reply" | jq -c '.chat // []')"
    if grep -qi 'no items\|nothing to clear' <<<"$chat"; then
        fail "the tag #refinedtypes:$tag named no items (did it load?): $reply"
    fi
    ctl wait 2
    counts=$(ctl inventory | jq -c '.counts')
    echo "  inventory counts after #refinedtypes:$tag: $counts"
    got=$(jq -r --arg i "$member" '.[$i] // 0' <<<"$counts")
    if [ "$TAGS_NEGATIVE" = 1 ] && [ "$tag" = energy_storage_disks ]; then
        echo "(tags-negative: asserting the energy disk survived its own tag, which must fail)"
        [ "$got" = 1 ] \
            || fail "TAGS_NEGATIVE: the energy disk is gone after clearing #refinedtypes:$tag ($counts), so the assertion is alive"
        echo "TAGS_NEGATIVE unexpectedly saw the energy disk survive"
        exit 0
    fi
    [ "$got" = 0 ] || fail "$member survived #refinedtypes:$tag: $counts"
    for keep in "$keep_a" "$keep_b" "$keep_c"; do
        got=$(jq -r --arg i "$keep" '.[$i] // 0' <<<"$counts")
        [ "$got" = 1 ] || fail "$keep was removed by #refinedtypes:$tag: $counts"
    done
}

tags_section() {
    echo "== slice 6 (evidence only): the three carried item tags each clear only their own family's disks =="
    # These three files have shipped since 0.1.2 (ten disk ids each); slice 2's coverage row
    # "the three c: tags" is about the *parent's* recipe-ingredient tags, not these. The
    # assertion is fail-capable in both directions: a tag that did not load consumes nothing
    # (the member stays in the inventory), and a wrong membership removes a disk that is not
    # in the tag. A part is in none of the three tags and is the in-run control. Each of the
    # three checks re-gives the four items in a cleared inventory, so they are independent.
    expect_tag energy_storage_disks refinedtypes:64k_energy_storage_disk \
        refinedtypes:1k_soul_storage_disk refinedtypes:64b_source_storage_disk refinedtypes:64k_energy_storage_part
    expect_tag soul_storage_disks refinedtypes:1k_soul_storage_disk \
        refinedtypes:64k_energy_storage_disk refinedtypes:64b_source_storage_disk refinedtypes:64k_energy_storage_part
    expect_tag source_storage_disks refinedtypes:64b_source_storage_disk \
        refinedtypes:64k_energy_storage_disk refinedtypes:1k_soul_storage_disk refinedtypes:64k_energy_storage_part
    echo "  final counts: $(ctl inventory | jq -c '.counts')"
    [ "$(inv_count refinedtypes:64k_energy_storage_part)" = 1 ] \
        || fail "the control part was removed by a tag it is not in: $(ctl inventory | jq -c '.counts')"
    ctl command "clear @s" >/dev/null
}

# The ten ids a carried tag actually declares, read from the shipped JSON rather than
# retyped. The energy file uses bare strings; the soul and source files use
# `{id: ..., required: false}` objects. Both shapes are read. The zip's copies are
# byte-identical to these tree files (verified in the record).
tag_ids() { # tag_ids FILE
    jq -r '[.values[] | if type == "string" then . else .id end] | .[]' "$1"
}

# expect_full_tag TAG FILE KEEP_A KEEP_B: every one of the ten ids declared in FILE
# must be consumed by `clear @s #refinedtypes:TAG`, while one disk from each of the
# other two families survives. Both the reply shape and all twelve parsed counts are
# asserted, so a tag that failed to load (clear names no items, consumes nothing)
# cannot pass.
expect_full_tag() {
    local tag=$1 file=$2 keep_a=$3 keep_b=$4
    local -a ids=()
    local counts chat item got reply
    mapfile -t ids < <(tag_ids "$file")
    [ "${#ids[@]}" = 10 ] \
        || fail "$file declares ${#ids[@]} ids, expected ten: $(jq -c . "$file")"

    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    ctl command "execute in minecraft:the_end run tp @s 40.5 64 3.5" >/dev/null
    ctl wait 4
    for item in "${ids[@]}" "$keep_a" "$keep_b"; do
        ctl give "$item" 1
    done
    ctl wait 4
    counts=$(ctl inventory | jq -c '.counts')
    echo "  setup for #refinedtypes:$tag: ${#ids[@]} declared ids from $(basename "$file") + 2 keepers: $counts"
    for item in "${ids[@]}" "$keep_a" "$keep_b"; do
        [ "$(inv_count "$item")" = 1 ] \
            || fail "the setup did not give $item once: $counts"
    done

    reply=$(ctl command "clear @s #refinedtypes:$tag")
    chat=$(echo "$reply" | jq -r '.chat // [] | join(" ")')
    echo "  clear #refinedtypes:$tag: $(echo "$reply" | jq -c '.chat // []')"
    if grep -qi 'no items\|nothing to clear' <<<"$chat"; then
        fail "the tag #refinedtypes:$tag named no items (did it load?): $reply"
    fi
    grep -qF 'Removed 10 item(s)' <<<"$chat" \
        || fail "clearing #refinedtypes:$tag did not remove all ten declared ids: $chat"

    ctl wait 2
    counts=$(ctl inventory | jq -c '.counts')
    echo "  inventory counts after #refinedtypes:$tag: $counts"
    if [ "$TAGS_NEGATIVE" = 1 ] && [ "$tag" = energy_storage_disks ]; then
        echo "(tags-negative: asserting ${ids[0]} survived its own tag, which must fail)"
        [ "$(jq -r --arg i "${ids[0]}" '.[$i] // 0' <<<"$counts")" = 1 ] \
            || fail "TAGS_NEGATIVE: ${ids[0]} is gone after clearing #refinedtypes:$tag ($counts), so the assertion is alive"
        echo "TAGS_NEGATIVE unexpectedly saw ${ids[0]} survive"
        exit 0
    fi
    for item in "${ids[@]}"; do
        got=$(jq -r --arg i "$item" '.[$i] // 0' <<<"$counts")
        [ "$got" = 0 ] || fail "$item survived #refinedtypes:$tag: $counts"
    done
    for keep in "$keep_a" "$keep_b"; do
        got=$(jq -r --arg i "$keep" '.[$i] // 0' <<<"$counts")
        [ "$got" = 1 ] || fail "$keep was removed by #refinedtypes:$tag: $counts"
    done
    ctl command "clear @s" >/dev/null
}

full_tags_section() {
    echo "== slice 7 (evidence only): all ten declared ids in each carried tag clear in game =="
    # Full membership, not one representative: a tag file could declare ten ids while
    # only the first loaded, and slice 6's single-member leg would not notice. Each of
    # the three checks re-derives its ten ids from the shipped file in a fresh inventory.
    local dir=$PORT/data/refinedtypes/tags/item
    expect_full_tag energy_storage_disks "$dir/energy_storage_disks.json" \
        refinedtypes:1k_soul_storage_disk refinedtypes:64b_source_storage_disk
    expect_full_tag soul_storage_disks "$dir/soul_storage_disks.json" \
        refinedtypes:64k_energy_storage_disk refinedtypes:64b_source_storage_disk
    expect_full_tag source_storage_disks "$dir/source_storage_disks.json" \
        refinedtypes:64k_energy_storage_disk refinedtypes:1k_soul_storage_disk
    echo "  final counts: $(ctl inventory | jq -c '.counts')"
}

# The block ids named by the shipped loot tables, read from the files rather than from
# the tier names. A loot table's path is its block's id; the file's single entry must
# name that same id, which is asserted here so a misnamed table cannot pass silently.
loot_ids() { # loot_ids -> one `refinedtypes:<id>` line per shipped table
    local f name entry
    for f in "$PORT"/data/refinedtypes/loot_table/blocks/*.json; do
        name="refinedtypes:$(basename "$f" .json)"
        entry=$(jq -r '.pools[0].entries[0].name // empty' "$f")
        [ "$entry" = "$name" ] || fail "$f names '$entry' but its path says '$name'"
        echo "$name"
    done
}

# expect_loot ID X Y Z LABEL NEG_ID: break a freshly placed block with a bare hand and
# with a pickaxe, asserting the parsed `.drops` of both. Survival is set on every call:
# a creative break would bypass the tool/harvest rule this leg is proving.
expect_loot() { # expect_loot ID X Y Z LABEL NEG_ID
    local id=$1 x=$2 y=$3 z=$4 label=$5 neg_id=$6
    local got bare bd reset with wd count
    ctl command "gamemode survival @s" >/dev/null
    # The previous break's block can be picked up into hotbar.0. Clear it every
    # iteration so slot 1 is a genuine empty hand for each id (measured: EXIT:1).
    ctl command "item replace entity @s hotbar.0 with minecraft:air" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $x $y $z $id" >/dev/null
    ctl wait 4
    got=$(ctl block "$x" "$y" "$z" | jq -r '.block // empty')
    [ "$got" = "$id" ] || fail "setblock $id at $x,$y,$z left '$got'"

    # Re-teleport before every break: over a 31-id run an End mob can shove the
    # player out of ctl's 4.5-block reach (measured: EXIT:1 at id 25).
    ctl tp "$x.5" "$y" "$((z + 1)).5" >/dev/null
    ctl select 1 >/dev/null
    ctl wait 2
    [ "$(ctl inventory | jq -r '.held.item // ""')" = "" ] \
        || fail "the 'bare hand' is holding $(ctl inventory | jq -r '.held.item'): $id"
    bare=$(ctl break "$x" "$y" "$z" --timeout 90) || fail "the bare-hand break of $id failed: $bare"
    bd=$(echo "$bare" | jq -c '.drops // {}')
    [ "$bd" = '{}' ] || fail "a bare hand harvested $id: $bd"

    reset=$(ctl command "execute in minecraft:the_end run setblock $x $y $z $id")
    ctl wait 4
    got=$(ctl block "$x" "$y" "$z" | jq -r '.block // empty')
    [ "$got" = "$id" ] || fail "the reset of $id at $x,$y,$z left '$got'"
    ctl tp "$x.5" "$y" "$((z + 1)).5" >/dev/null
    ctl select 2 >/dev/null
    ctl wait 4
    [ "$(ctl inventory | jq -r '.held.item // ""')" = "minecraft:diamond_pickaxe" ] \
        || fail "slot 2 is not the pickaxe before breaking $id: $(ctl inventory | jq -c '.held')"
    with=$(ctl break "$x" "$y" "$z" --timeout 90) || fail "the pickaxe break of $id failed: $with"
    wd=$(echo "$with" | jq -c '.drops // {}')
    echo "  [$label] $id: hand=$bd pickaxe=$wd"

    count=$(echo "$with" | jq -r --arg i "$id" '.drops[$i] // 0')
    if [ "$LOOT_NEGATIVE" = 1 ] && [ "$id" = "$neg_id" ]; then
        echo "(loot-negative: asserting $id drops at count 2, which must fail)"
        [ "$count" = 2 ] \
            || fail "LOOT_NEGATIVE: $id dropped $count, not 2, so the assertion is alive"
        echo "LOOT_NEGATIVE unexpectedly saw $id drop two"
        exit 0
    fi
    [ "$wd" = "{\"$id\":1}" ] \
        || fail "$id did not drop itself at count 1 for a pickaxe: $wd"
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
}

loot_section() {
    echo "== slice 8 (evidence only): every carried block loot table drops its own block =="
    local -a ids=()
    mapfile -t ids < <(loot_ids)
    [ "${#ids[@]}" = 31 ] || fail "found ${#ids[@]} shipped loot tables, expected 31"
    local neg_id=${ids[0]}
    # Real-time breaks need survival. Haste only shortens them; it changes neither
    # `canHarvest` (the mineable/pickaxe rule) nor what the loot table drops.
    ctl command "gamemode survival @s" >/dev/null
    ctl command "effect give @s minecraft:resistance 900 4 true" >/dev/null
    ctl command "effect give @s minecraft:regeneration 900 4 true" >/dev/null
    ctl command "effect give @s minecraft:haste 900 4 true" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl give minecraft:diamond_pickaxe 1 >/dev/null
    ctl wait 4
    # The single pickaxe goes in hotbar.1 (slot 2), leaving hotbar.0 (slot 1) a real
    # empty hand. Giving it *after* clearing slot 1 put it in slot 1 and made the
    # hand differential vacuous (measured: EXIT:1, "a bare hand harvested …").
    ctl command "item replace entity @s hotbar.1 with minecraft:diamond_pickaxe" >/dev/null
    ctl command "item replace entity @s hotbar.0 with minecraft:air" >/dev/null
    ctl command "execute in minecraft:the_end run tp @s 46.5 64 1.5" >/dev/null
    local i
    for i in "${!ids[@]}"; do
        expect_loot "${ids[$i]}" 46 64 0 "$((i + 1))/${#ids[@]}" "$neg_id"
    done
    ctl command "gamemode creative @s" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
    echo "  all ${#ids[@]} carried block loot tables asserted"
}

# `PARTS_ONLY=1` runs just the parts leg: the 27 part ids each consumed by a carried
# recipe. `PARTS_NEGATIVE=1` inverts the first id's assertion and must FAIL.
if [ "$PARTS_ONLY" = 1 ]; then
    parts_section
    echo "PASS: the 27 storage parts are each consumed in game by a carried recipe that crafts its declared output and count, with a wrong-ingredient control per part"
    exit 0
fi

# `FIRE_ONLY=1` runs just the slice-5 leg: the red proof against a package without the
# fire-resistance declarations, and the inverted assertion (`SELFTEST=1`). It is a launch plus
# a lava pool and six summons, so a red leg costs a minute rather than the whole scenario.
if [ "$FIRE_ONLY" = 1 ]; then
    fire_section
    echo "PASS: a dropped storage disk (all three families) and a storage block survive sixty ticks in lava while a part and a vanilla diamond are destroyed"
    exit 0
fi

# `MENU_ONLY=1` runs just the menu leg: the red proof against a build without the menu, and the
# inverted assertion. It is a launch plus fourteen block placements, so a red leg costs a minute
# rather than the whole scenario.
if [ "$MENU_ONLY" = 1 ]; then
    menu_section
    echo "PASS: the Network Energizer opens the port's own menu whose data slots carry the network's stored energy and capacity, with the bar drawn from them"
    exit 0
fi

# `MENU_EXTREMES_ONLY=1` runs just the extremes leg: a creative disk and an infinite
# one in the parent's drive, the menu's eight limbs reassembled. `MENU_EXTREME_NEGATIVE=1`
# inverts the creative top limb and must FAIL; the hosted SELFTEST leg reaches it
# through `-f selftest_name=menu-extreme`.
if [ "$MENU_EXTREMES_ONLY" = 1 ]; then
    menu_extremes_section
    echo "PASS: the Network Energizer's eight menu slots carry a creative store's Long.MAX_VALUE (top limb 0x7FFF) and an infinite store's unbounded capacity exactly, with the bar full for both"
    exit 0
fi

# `MENU_OFFLINE_ONLY=1` runs just the offline leg: a controller break, the menu's
# eight zero limbs and the empty bar over its full trough. `MENU_OFFLINE_NEGATIVE=1`
# inverts the capacity assertion and must FAIL; the hosted SELFTEST leg reaches it
# through `-f selftest_name=menu-offline`.
if [ "$MENU_OFFLINE_ONLY" = 1 ]; then
    menu_offline_section
    echo "PASS: an offline network's energizer menu carries eight zero limbs (stored 0/0) and draws an empty bar over its full trough, even with a charged buffer, while the same network online reads its 64k capacity"
    exit 0
fi

# `ENERGIZER_STATE_ONLY=1` runs just the active-state leg: a controller break and
# restore, the block property against the payload at each step.
# `ENERGIZER_STATE_NEGATIVE=1` inverts the restored assertion and must FAIL; the
# hosted SELFTEST leg reaches it through `-f selftest_name=energizer-state`.
if [ "$ENERGIZER_STATE_ONLY" = 1 ]; then
    energizer_state_section
    echo "PASS: the energizer's block property is active=false offline while its payload keeps active, and both are active again after the controller is restored"
    exit 0
fi

# `MENU_RESTORED_ONLY=1` runs just the restored-menu leg: the offline read, the
# controller restore, and the menu's limbs again. `MENU_RESTORED_NEGATIVE=1`
# inverts the capacity assertion and must FAIL; the hosted SELFTEST leg reaches
# it through `-f selftest_name=menu-restored`.
if [ "$MENU_RESTORED_ONLY" = 1 ]; then
    menu_restored_section
    echo "PASS: after the controller returns, the energizer's menu reads the 64k tier's capacity and the buffer fallback (1..1000), the reverse of its offline eight zeros, with the bar drawn as a sliver over its trough"
    exit 0
fi

# `MENU_RESTORED_CHARGED_ONLY=1` runs just the restored-charged leg: the 64k
# block charged, the controller broken and restored, and the menu's limbs again
# - now carrying the block's own amount instead of the buffer fallback.
# `MENU_RESTORED_CHARGED_NEGATIVE=1` inverts the stored assertion and must FAIL;
# the hosted SELFTEST leg reaches it through
# `-f selftest_name=menu-restored-charged`.
if [ "$MENU_RESTORED_CHARGED_ONLY" = 1 ]; then
    menu_restored_charged_section
    echo "PASS: after the controller returns, the energizer's menu over a charged 64k block reads the block's own stored amount (4300..5000) and the 64k tier's capacity exactly, with the bar drawn as a small gauge over its trough"
    exit 0
fi

# `MENU_BOUNDARY_ONLY=1` runs just the boundary leg: 60 FE into the 64k block,
# the menu read while it is charged, then drained to empty and read again as
# the energizer's buffer. `MENU_BOUNDARY_NEGATIVE=1` inverts the post-drain
# assertion and must FAIL; the hosted SELFTEST leg reaches it through
# `-f selftest_name=menu-boundary`.
if [ "$MENU_BOUNDARY_ONLY" = 1 ]; then
    menu_boundary_section
    echo "PASS: the energizer's menu readout crosses from the charged 64k block's own amount (1..60) to the energizer's buffer in one continuous run as the block drains to 0, with the capacity still the 64k tier's"
    exit 0
fi

# `MENU_HALF_ONLY=1` runs just the half-charge gauge leg: 32,000 into the 64k
# block, the menu's limbs and the screenshot's 16x70 bar at the midpoint.
# `MENU_HALF_NEGATIVE=1` asserts the bar reads empty and must FAIL; the hosted
# SELFTEST leg reaches it through `-f selftest_name=menu-half`.
if [ "$MENU_HALF_ONLY" = 1 ]; then
    menu_half_section
    echo "PASS: a half-charged 64k block reads 31,900..32,000 over the 64k capacity in the energizer menu's eight limbs, and the screenshot measures the gauge half full (about 35 of 70 GUI px filled, about 35 dark)"
    exit 0
fi

# `TAGS_ONLY=1` runs just the evidence-only tag leg: a launch, three fresh four-item setups
# and three clears.
if [ "$TAGS_ONLY" = 1 ]; then
    tags_section
    echo "PASS: the port's three carried item tags are loaded in game; clearing each #refinedtypes:*_storage_disks takes only its own family's disk and leaves the other two families and a part, as the parsed inventory counts show"
    exit 0
fi

# `FULL_TAGS_ONLY=1` runs just the evidence-only full-membership leg: a launch, three
# fresh twelve-item setups and three clears. `TAGS_NEGATIVE=1` inverts one declared id
# and must FAIL.
if [ "$FULL_TAGS_ONLY" = 1 ]; then
    full_tags_section
    echo "PASS: all ten declared ids of each of the port's three carried item tags are consumed by their own #refinedtypes:*_storage_disks clear (parsed reply: Removed 10 item(s)), while one disk of each other family survives, as the parsed inventory counts show"
    exit 0
fi

# `LOOT_ONLY=1` runs just the evidence-only loot-table leg: a launch, one arena and a
# bounded loop over all 31 shipped tables (two real-time breaks each). `LOOT_NEGATIVE=1`
# inverts one id's count and must FAIL.
if [ "$LOOT_ONLY" = 1 ]; then
    loot_section
    echo "PASS: all 31 carried block loot tables drop their own block at count 1 for a pickaxe and nothing for a bare hand, asserted from the parsed ctl break .drops with one line per id"
    exit 0
fi

# `FULL_FIRE_ONLY=1` runs just the evidence-only full-fire leg: a launch, one lava pool
# and a bounded loop over all 60 declarations (one summon, 60 ticks and one parsed entity
# read each). `FIRE_NEGATIVE=1` inverts one declared id and must FAIL.
if [ "$FULL_FIRE_ONLY" = 1 ]; then
    full_fire_section
    echo "PASS: all 60 fire-resistant declarations survive 60 ticks in lava with exactly one parsed entity of their own id, one line per id, while an undeclared part and a vanilla diamond are destroyed"
    exit 0
fi

# `PLAIN_ONLY=1` runs just the evidence-only non-fire-resistance leg: a launch, one lava
# pool and a bounded loop over all 28 plain declarations (one summon, 60 ticks and one
# parsed entity read each). `PLAIN_NEGATIVE=1` inverts one plain id and must FAIL.
if [ "$PLAIN_ONLY" = 1 ]; then
    plain_section
    echo "PASS: all 28 non-fire-resistant declarations (27 parts and the network energizer block item) are destroyed after 60 ticks in lava with zero parsed entities of their own id, one line per id, while a declared 64k energy storage disk survives as the positive control"
    exit 0
fi

# `BLOCKAMOUNT_ONLY=1` runs just the evidence-only break-carry leg: a launch, one arena and
# a bounded loop over all 30 storage blocks (one one-block network, insert, break and replace
# each). `BLOCKAMOUNT_NEGATIVE=1` inverts one finite id's restored amount and must FAIL.
if [ "$BLOCKAMOUNT_ONLY" = 1 ]; then
    blockamount_section
    echo "PASS: all 30 storage blocks carry their stored Amount onto their own item as minecraft:block_entity_data naming refinedtypes:node when broken with a pickaxe and restore it over the tier's declared capacity when placed back, while a freshly given block places 0, asserted from parsed replies with one line per id"
    exit 0
fi

# `DISKAMOUNT_ONLY=1` runs just the evidence-only disk-amount leg: a launch, one arena and a
# bounded loop over all 30 storage disks. `DISKAMOUNT_NEGATIVE=1` inverts one finite id's
# restored amount and must FAIL.
if [ "$DISKAMOUNT_ONLY" = 1 ]; then
    diskamount_section
    echo "PASS: all 30 storage disks carry their stored amount into the refinedtypes:stored component in the parent's drive, out of the drive and back in again, restoring <amount>/<capacity> over the tier's declared capacity while a fresh disk reads 0, asserted from parsed replies with one line per id"
    exit 0
fi

# `DISKDRAIN_ONLY=1` runs just the evidence-only drain leg: a launch and a bounded loop over
# the ten energy disks. `DISKDRAIN_NEGATIVE=1` inverts one finite id's fall and must FAIL.
if [ "$DISKDRAIN_ONLY" = 1 ]; then
    diskdrain_section
    echo "PASS: all ten energy storage disks drain by the usage from the info line over the elapsed ticks from the replies, write that exact amount back into refinedtypes:stored on removal, and keep the amount on a network with no energizer (creative disks stay full), asserted from parsed replies with one line per id"
    exit 0
fi

# `BLOCKDRAIN_ONLY=1` runs just the evidence-only block-drain leg: a launch and a bounded loop
# over the ten energy blocks. `BLOCKDRAIN_NEGATIVE=1` inverts one finite id's fall and must FAIL.
if [ "$BLOCKDRAIN_ONLY" = 1 ]; then
    blockdrain_section
    echo "PASS: all ten energy storage blocks drain by the usage from the info line over the elapsed ticks from the replies, carry the drained Amount onto their own item when broken and restore it when placed back, and keep the amount on a network with no energizer (creative blocks stay full), asserted from parsed replies with one line per id"
    exit 0
fi

# `MIXED_ONLY=1` runs just the top-up combined disk+block leg: a launch and one network.
# `MIXED_NEGATIVE=1` inverts the combined fall and must FAIL.
if [ "$MIXED_ONLY" = 1 ]; then
    mixed_section
    echo "PASS: one network with a storage disk and a storage block sums both forms' capacity (128000 = 64000+64000), takes one shared 100000 deposit, and the energizer's drain keeps the persisted disk+block sum falling by exactly the usage over the replies' ticks, with no fall when the energizer is gone"
    exit 0
fi

# `MENU_MIXED_ONLY=1` runs just the mixed disk+block menu leg: a launch and one
# network. `MENU_MIXED_NEGATIVE=1` inverts the capacity assertion and must FAIL.
if [ "$MENU_MIXED_ONLY" = 1 ]; then
    menu_mixed_section
    echo "PASS: the Network Energizer's menu on one network holding a 64k energy disk and a 64k energy block reassembles the shared 100000 deposit (99,000..100,000) over the summed 128000 capacity, with the gauge at ~78% of its 70 GUI px"
    exit 0
fi

# `BUFFER_CARRY_ONLY=1` runs just the energizer's buffer round trip: a launch and one
# network. `BUFFER_CARRY_NEGATIVE=1` inverts the restored-buffer assertion and must FAIL.
if [ "$BUFFER_CARRY_ONLY" = 1 ]; then
    buffer_section
    echo "PASS: the Network Energizer's 1,000 FE buffer, drained to a mid charge, rides on its own item as minecraft:block_entity_data naming refinedtypes:node when broken with a pickaxe, is restored on placement within a few ticks of drain, and a fresh item places the default full buffer"
    exit 0
fi

# `ENERGIZER_CLAMP_ONLY=1` runs just the buffer carry's clamp and empty branches: a
# launch and one network. `ENERGIZER_CLAMP_NEGATIVE=1` inverts the clamp assertion and
# must FAIL.
if [ "$ENERGIZER_CLAMP_ONLY" = 1 ]; then
    energizer_clamp_section
    echo "PASS: a doctored Network Energizer payload of 999,999 FE places the full clamped 1,000/1,000 buffer (the saved Buffer reads 1000), and a buffer drained to 0 rides nothing on its drop (no block_entity_data) while the same block at a full buffer carried Buffer 1000, all read from parsed replies"
    exit 0
fi

# `PAYLOAD_TYPE_ONLY=1` runs just the payload reader's integer branches: a launch
# and two one-block networks. `PAYLOAD_TYPE_NEGATIVE=1` inverts the Int restore
# assertion and must FAIL.
if [ "$PAYLOAD_TYPE_ONLY" = 1 ]; then
    payload_section
    echo "PASS: a storage block given with an Int Amount (5000, no L) restores 5000/256000 and saves 5000, a Byte Amount (64b) restores 64/256000 and saves 64, a negative payload (-5L) restores nothing on a fresh network (0/256000) and its own drop carries no Amount, a String payload (\"5\") is refused (0/256000), all read from parsed replies"
    exit 0
fi

# `ENERGIZER_TYPE_ONLY=1` runs just the energizer payload's integer types: a launch
# and one network. `ENERGIZER_TYPE_NEGATIVE=1` inverts the Int Buffer assertion and
# must FAIL.
if [ "$ENERGIZER_TYPE_ONLY" = 1 ]; then
    energizer_type_section
    echo "PASS: a Network Energizer given with an Int Buffer (500, no L) places 500 and still reads 500/1000 after a tick, the info line and the block's saved Buffer agreeing on 500, all read from parsed replies"
    exit 0
fi

# `BUFFER_REFILL_ONLY=1` runs just the refill question: a launch and one network.
# `BUFFER_REFILL_NEGATIVE=1` asserts the buffer rose (it does not) and must FAIL.
if [ "$BUFFER_REFILL_ONLY" = 1 ]; then
    buffer_refill_section
    echo "PASS: the Network Energizer's buffer, drained to a mid charge with its 64k block removed, is not refilled when the block comes back carrying its whole 64k: it reads the same drained value after 100 ticks while the network's energy stays covered"
    exit 0
fi

# `BUFFER_SPLIT_ONLY=1` runs just the storage/buffer split: a launch and one network.
# `BUFFER_SPLIT_NEGATIVE=1` asserts the fall is a whole number of usage ticks (no
# storage credit) and must FAIL.
if [ "$BUFFER_SPLIT_ONLY" = 1 ]; then
    buffer_split_section
    echo "PASS: the Network Energizer draws the network's storage first and its buffer only for the shortfall: after inserting exactly 1 FE the block reads 0 and the buffer's fall over the replies' span is 2 x ticks - 1 (odd), while a 40 FE insert leaves the buffer unmoved until the storage is spent"
    exit 0
fi

echo "== the three families' blocks exist and the network is online =="
ctl command "execute in minecraft:the_end run setblock 40 64 0 refinedstorage:controller"
ctl command "execute in minecraft:the_end run setblock 41 64 0 refinedstorage:cable"
ctl command "execute in minecraft:the_end run setblock 42 64 0 refinedstorage:disk_drive"
ctl command "execute in minecraft:the_end run setblock 43 64 0 refinedtypes:network_energizer"
ctl command "execute in minecraft:the_end run setblock 44 64 0 refinedtypes:64k_energy_storage_block"
ctl command "execute in minecraft:the_end run setblock 45 64 0 refinedtypes:64k_soul_storage_block"
ctl wait 20
# The first assertion of the run: the add-on's blocks are in the game (the control leg dies
# here, because without the packages the ids are unknown and the block is air).
expect_state 44 64 0 'refinedtypes:64k_energy_storage_block'
expect_state 45 64 0 'refinedtypes:64k_soul_storage_block'
expect_state 43 64 0 'refinedtypes:network_energizer'
expect_info $ENERGIZER 64 0 "online (2 storage, 1 energizer, 1 controller, 1 drive, 0 grid)"
expect_info $ENERGIZER 64 0 "energy 0/64000; soul 0/65536; source 0/0"
expect_info $ENERGIZER 64 0 "usage 8 FE/t"
expect_state $ENERGIZER 64 0 'active=true'

echo "== with nothing stored the energizer runs on its buffer, then goes inactive =="
ctl wait 200
expect_info $ENERGIZER 64 0 "energizer 0/1000 inactive"
expect_state $ENERGIZER 64 0 'active=false'

echo "== a deposit fills the 64k block, and the usage drains it =="
REPLY=$(deposit $ENERGIZER 64 0 energy 5000)
echo "  deposit: $REPLY"
case "$REPLY" in
    *"Deposited 5000 energy"*) ;;
    *) fail "the deposit was not accepted: $REPLY" ;;
esac
case "$REPLY" in
    *"holds 5000/64000"*) ;;
    *) fail "the network does not report the deposit in its 64k block: $REPLY" ;;
esac
# The ticks between the deposit and the read are the energizer's usage, so the amount read
# back is a little under 5000.
AFTER=$(stored $ENERGIZER 64 0 energy)
echo "  energy just after the deposit: $AFTER"
[ -n "$AFTER" ] || fail "the info line has no energy amount: $(info $ENERGIZER 64 0)"
[ "$AFTER" -le 5000 ] && [ "$AFTER" -ge 4900 ] \
    || fail "the deposit did not land in the 64k block: $AFTER of 5000"
expect_state $ENERGIZER 64 0 'active=true'
ctl wait 100
BEFORE=$(stored $ENERGIZER 64 0 energy)
echo "  energy after 100 ticks: $BEFORE"
[ -n "$BEFORE" ] || fail "the info line has no energy amount: $(info $ENERGIZER 64 0)"
[ "$BEFORE" -lt "$AFTER" ] || fail "the energizer did not drain the storage: $BEFORE, was $AFTER"
[ "$BEFORE" -gt 3000 ] || fail "the storage drained far faster than 8 FE/t: $BEFORE left"

echo "== the usage is the nodes': breaking the soul block drops it to 2 FE/t =="
ctl command "execute in minecraft:the_end run setblock 45 64 0 minecraft:air"
ctl wait 12
expect_info $ENERGIZER 64 0 "usage 2 FE/t"
expect_info $ENERGIZER 64 0 "soul 0/0"

echo "== with no energy storage a deposit is refused =="
ctl command "execute in minecraft:the_end run setblock 44 64 0 minecraft:air"
ctl wait 12
expect_info $ENERGIZER 64 0 "energy 0/0"
REPLY=$(deposit $ENERGIZER 64 0 energy 4000)
echo "  deposit with no storage: $REPLY"
case "$REPLY" in
    *"took 0 of 4000 energy"*) ;;
    *) fail "a deposit with no energy storage was not refused: $REPLY" ;;
esac

echo "== a refinedtypes disk goes into the parent's drive and is the network's storage =="
ctl give refinedtypes:64k_energy_storage_disk 1
ctl wait 4
ctl select refinedtypes:64k_energy_storage_disk
ctl wait 4
ctl command "execute in minecraft:the_end run tp @s 42.5 64 2.5"
ctl wait 4
ctl interact $DISK_DRIVE 64 0
ctl wait 8
[ "$(count_of refinedtypes:64k_energy_storage_disk)" = 0 ] \
    || fail "the disk stayed in the hand: $(ctl inventory | jq -c '[.hotbar[] | select(.item != null)]')"
slots $DISK_DRIVE 64 0 | jq -e '[.[] | select(.item == "refinedtypes:64k_energy_storage_disk")] | length == 1' >/dev/null \
    || fail "the parent's drive does not hold the disk: $(slots $DISK_DRIVE 64 0)"
echo "  drive: $(slots $DISK_DRIVE 64 0)"
expect_info $ENERGIZER 64 0 "energy 0/64000"
REPLY=$(deposit $ENERGIZER 64 0 energy 4000)
echo "  deposit into the disk: $REPLY"
case "$REPLY" in
    *"Deposited 4000 energy"*) ;;
    *) fail "the disk did not take the deposit: $REPLY" ;;
esac
case "$REPLY" in
    *"holds 4000/64000"*) ;;
    *) fail "the disk is not the network's energy storage: $REPLY" ;;
esac

echo "== the energizer drains the disk, writing the amount back into the item =="
# A storage block again, so the network has a usage to pay: the disk is the only energy
# storage, so what the energizer takes comes out of the disk's item component. It goes at 44,
# beside the energizer, because 45 was cut off from the component when 44 was broken.
ctl command "execute in minecraft:the_end run setblock 44 64 0 refinedtypes:64k_soul_storage_block"
ctl wait 12
expect_info $ENERGIZER 64 0 "usage 6 FE/t"
ctl wait 150
LEFT=$(stored $ENERGIZER 64 0 energy)
echo "  energy after 150 ticks: $LEFT"
[ -n "$LEFT" ] || fail "the info line has no energy amount: $(info $ENERGIZER 64 0)"
if [ "$DRAIN_SELFTEST" = 1 ]; then
    echo "(drain-selftest: asserting the disk kept all 4000, which must fail)"
    [ "$LEFT" -eq 4000 ] || fail "DRAIN_SELFTEST: the disk was drained to $LEFT, so the assertion is alive"
    echo "DRAIN_SELFTEST unexpectedly saw the disk undrained"
    exit 0
fi
[ "$LEFT" -lt 4000 ] || fail "the energizer did not drain the disk: $LEFT of 4000 left"
[ "$LEFT" -gt 1000 ] || fail "the disk drained far faster than 6 FE/t: $LEFT left"

echo "== a broken controller takes the network offline; the disk keeps its amount =="
ctl command "gamemode survival"
undying
ctl give minecraft:diamond_pickaxe 1
ctl wait 4
ctl select minecraft:diamond_pickaxe
ctl command "execute in minecraft:the_end run tp @s 40.5 64 2.5"
ctl wait 6
ctl break 40 64 0
ctl wait 12
ctl command "clear @s refinedstorage:controller"
ctl command "execute in minecraft:the_end run kill @e[type=item]"
ctl command "gamemode creative"
ctl wait 4
expect_info $ENERGIZER 64 0 "offline"
expect_info $ENERGIZER 64 0 "energy 0/0"
REPLY=$(deposit $ENERGIZER 64 0 energy 100)
echo "  deposit while offline: $REPLY"
case "$REPLY" in
    *"network is offline"*) ;;
    *) fail "a deposit on an offline network was not refused: $REPLY" ;;
esac
ctl command "execute in minecraft:the_end run setblock 40 64 0 refinedstorage:controller"
ctl wait 20
expect_info $ENERGIZER 64 0 "online"
KEPT=$(stored $ENERGIZER 64 0 energy)
echo "  energy after the controller came back: $KEPT (was $LEFT offline)"
[ -n "$KEPT" ] || fail "the info line has no energy amount: $(info $ENERGIZER 64 0)"
[ "$KEPT" -le "$LEFT" ] || fail "the disk gained energy while offline: $KEPT, was $LEFT"
# The offline leg itself takes a few dozen ticks (breaking the controller with a pickaxe,
# the restore, the reads), and the network pays its usage for each of them once it is back;
# 500 FE is well under what a reset would show and well over those ticks.
[ "$KEPT" -ge "$((LEFT - 500))" ] \
    || fail "the disk lost far more than the usage while the controller was away: $KEPT, was $LEFT"

echo "== the crafting chain: every carried recipe crafts in game =="
# Slice 2. The driver reads this package's own data/refinedtypes/recipe/** and crafts
# every file it finds (108: the jar's 109 minus the one the pin cannot load), asserting
# each output id and count, that the ingredients were consumed, and a wrong-ingredient
# counterfactual per recipe. A dropped recipe fails the run, not the bookkeeping.
python3 -u "$PORT/tools/recipe_check.py" "$SOCK" "$CTL" 36 64 8 || fail "the recipe check failed"

parts_section

echo "== a storage block drops itself with the tool its tag declares, and not without =="
# The loot-table differential: requires_tool + #minecraft:mineable/pickaxe must drop the
# block for a pickaxe and nothing for a bare hand. It also proves the carried table parses
# (a 26.3 shape defect leaves the block empty).
ctl command "execute in minecraft:the_end run setblock 46 64 0 refinedtypes:256k_energy_storage_block"
ctl wait 6
expect_state 46 64 0 'refinedtypes:256k_energy_storage_block'
ctl command "execute in minecraft:the_end run tp @s 46.5 64 1.5"
ctl command "gamemode survival"
undying
ctl command "clear @s"
ctl wait 4
# A bare hand takes ~23 s on hardness 4.5, close to ctl's 30 s default on a loaded box.
BARE=$(ctl break 46 64 0 --timeout 90) || fail "the bare-hand break failed: $BARE"
echo "  bare hand: $(echo "$BARE" | jq -c '{drops, items_left_on_ground}')"
[ "$(echo "$BARE" | jq -r '.drops["refinedtypes:256k_energy_storage_block"] // 0')" = 0 ] \
    || fail "a bare hand harvested the storage block: $(echo "$BARE" | jq -c '.drops')"
ctl command "execute in minecraft:the_end run setblock 46 64 0 refinedtypes:256k_energy_storage_block"
ctl wait 6
ctl give minecraft:diamond_pickaxe 1
ctl wait 4
ctl select minecraft:diamond_pickaxe
ctl wait 4
WITH=$(ctl break 46 64 0 --timeout 90) || fail "the pickaxe break failed: $WITH"
echo "  pickaxe: $(echo "$WITH" | jq -c '{drops, items_left_on_ground}')"
[ "$(echo "$WITH" | jq -r '.drops["refinedtypes:256k_energy_storage_block"] // 0')" = 1 ] \
    || fail "the storage block did not drop itself with a pickaxe: $(echo "$WITH" | jq -c '.drops')"
ctl command "gamemode creative"
ctl command "clear @s"
ctl command "execute in minecraft:the_end run kill @e[type=item]"
ctl wait 4


echo "== slice 3: a storage block's own item carries the amount it held =="
# Gap 3 / deviation 3: until 0.1.2 a broken storage block dropped a full-capacity, empty
# block. `block_drops` writes the amount onto the block's own item as
# `minecraft:block_entity_data`, and the item's Part clamps it back on placement. Two
# one-block-deep networks with no energizer, so nothing draws the amount while it is read.
ctl command "execute in minecraft:the_end run setblock 50 64 0 refinedstorage:controller"
ctl command "execute in minecraft:the_end run setblock 51 64 0 refinedstorage:cable"
ctl command "execute in minecraft:the_end run setblock 52 64 0 refinedtypes:256k_energy_storage_block"
ctl wait 16
expect_state 52 64 0 'refinedtypes:256k_energy_storage_block'
expect_info 50 64 0 "online (1 storage, 0 energizer, 1 controller, 0 drive, 0 grid)"
expect_info 50 64 0 "energy 0/256000"
REPLY=$(deposit 52 64 0 energy 5000)
echo "  deposit: $REPLY"
case "$REPLY" in
    *"Deposited 5000 energy"*) ;;
    *) fail "the 256k block did not take the 5000 energy: $REPLY" ;;
esac
case "$REPLY" in
    *"holds 5000/256000"*) ;;
    *) fail "the network does not report the 5000 in its 256k block: $REPLY" ;;
esac
SAVED=$(ctl command "data get block 52 64 0 Amount")
echo "  block saved data: $(head -c 200 <<<"$SAVED")"
case "$SAVED" in
    *5000*) ;;
    *) fail "the block's own saved data does not hold 5000: $SAVED" ;;
esac

# Broken with the tool its tag declares, in survival (a creative break drops nothing).
tool_up
ctl command "execute in minecraft:the_end run tp @s 52.5 64 1.5" >/dev/null
ctl wait 6
BROKEN=$(ctl break 52 64 0 --timeout 60) || fail "the storage block break failed: $BROKEN"
echo "  break: $(echo "$BROKEN" | jq -c '{block, drops, picked_up}')"
[ "$(echo "$BROKEN" | jq -r '.block')" = "minecraft:air" ] || fail "the 256k block did not break: $BROKEN"
[ "$(echo "$BROKEN" | jq -r '.drops["refinedtypes:256k_energy_storage_block"] // 0')" = 1 ] \
    || fail "the 256k block did not drop itself: $(echo "$BROKEN" | jq -c '.drops')"
pickup refinedtypes:256k_energy_storage_block 52 64 0
HELD=$(ctl command "data get entity @s SelectedItem")
echo "  dropped item: $(head -c 400 <<<"$HELD")"
case "$HELD" in
    *block_entity_data*) ;;
    *) fail "the dropped block item carries no block entity data: $HELD" ;;
esac
case "$HELD" in
    *"Amount: 5000L"*) ;;
    *) fail "the dropped block item does not carry the 5000 it held: $HELD" ;;
esac

# That very item back: the block must read 5000 again, not the tier's empty default.
place_item 52 64 0 refinedtypes:256k_energy_storage_block
expect_info 50 64 0 "energy 5000/256000"
RESTORED=$(ctl command "data get block 52 64 0 Amount")
echo "  placed block saved data: $(head -c 200 <<<"$RESTORED")"
case "$RESTORED" in
    *5000*) ;;
    *) fail "the replaced block's saved data does not hold 5000: $RESTORED" ;;
esac
if [ "$NEGATIVE" = 1 ]; then
    echo "(negative: asserting the replaced block is still empty, which must fail)"
    [ "$(stored 50 64 0 energy)" = 0 ] \
        || fail "NEGATIVE: the replaced block reads $(stored 50 64 0 energy)/256000, so the assertion is alive"
    echo "NEGATIVE unexpectedly saw the replaced block empty"
    exit 0
fi

# The differential: a freshly given block carries nothing, so it places empty.
ctl command "gamemode creative @s" >/dev/null
ctl command "clear @s" >/dev/null
ctl command "execute in minecraft:the_end run setblock 54 64 0 refinedstorage:controller"
ctl command "execute in minecraft:the_end run setblock 55 64 0 refinedstorage:cable"
ctl wait 12
ctl give refinedtypes:256k_energy_storage_block 1
ctl wait 4
place_item 56 64 0 refinedtypes:256k_energy_storage_block
expect_info 54 64 0 "online (1 storage, 0 energizer, 1 controller, 0 drive, 0 grid)"
expect_info 54 64 0 "energy 0/256000"

# A doctored payload naming more than the tier holds must clamp: 999,999,999 on a 256k
# block places 256,000. The item's Part is the clamp (the engine's own placement path
# cannot merge a mod block entity's `block_entity_data`).
ctl command "execute in minecraft:the_end run setblock 56 64 0 minecraft:air"
# A creative placement keeps the stack, so the plain block is still in hand: clear it, or
# `ctl select` would pick that one and the doctored stack would never be read.
ctl command "clear @s" >/dev/null
ctl wait 4
GIVEN=$(ctl command "give @s refinedtypes:256k_energy_storage_block[minecraft:block_entity_data={id:\"refinedtypes:node\",Amount:999999999L}]")
echo "  doctored give: $(head -c 240 <<<"$GIVEN")"
ctl wait 4
[ "$(inv_count refinedtypes:256k_energy_storage_block)" -ge 1 ] \
    || fail "the doctored block item did not reach the inventory: $GIVEN"
ctl select refinedtypes:256k_energy_storage_block >/dev/null
ctl wait 2
DOCTORED=$(ctl command "data get entity @s SelectedItem")
echo "  doctored item: $(head -c 300 <<<"$DOCTORED")"
case "$DOCTORED" in
    *999999999*) ;;
    *) fail "the doctored item does not carry 999999999: $DOCTORED" ;;
esac
place_item 56 64 0 refinedtypes:256k_energy_storage_block
expect_info 54 64 0 "energy 256000/256000"
CLAMPED=$(ctl command "data get block 56 64 0 Amount")
echo "  doctored block saved data: $(head -c 200 <<<"$CLAMPED")"
case "$CLAMPED" in
    *256000*) ;;
    *) fail "the doctored 999999999 was not clamped to 256000: $CLAMPED" ;;
esac

ctl command "gamemode creative @s" >/dev/null
ctl command "clear @s" >/dev/null
ctl command "execute in minecraft:the_end run kill @e[type=item]" >/dev/null
ctl wait 4

menu_section

menu_extremes_section

menu_offline_section

menu_restored_section

menu_restored_charged_section

menu_boundary_section

menu_half_section

tags_section

full_tags_section

loot_section

fire_section

full_fire_section

plain_section

blockamount_section

diskamount_section

diskdrain_section

blockdrain_section

buffer_section

energizer_clamp_section

energizer_type_section

buffer_refill_section

buffer_split_section

payload_section

mixed_section

menu_mixed_section

echo "  (slice 14: the ten energy blocks' drain-side write-back is proved in the BLOCKDRAIN_ONLY leg)"

echo "PASS: the three families' blocks are on the network (energy 0/64000, soul 0/65536, usage 8 FE/t), the energizer drains its 1000 FE buffer to inactive and then runs off the network's energy storage (5000 deposited into the 64k block and drained by the usage; 4000 deposited into a disk in the parent's drive, drained and written back into the item), breaking the soul block drops the usage to 2 FE/t, a deposit with no energy storage is refused, an offline network reports nothing while the disk keeps its amount, all 108 carried recipes craft in game with their declared output and count (each with a wrong-ingredient control), a storage block drops itself for a pickaxe and not for a bare hand, a broken 256k block's own item carries its 5000 energy so placing it back reads 5000/256000 (a fresh item places 0/256000 and a payload doctored to 999999999 clamps to 256000), and the Network Energizer opens the port's own menu (title 'Network Energizer', no container slot) whose eight data slots carry the network's 5000 stored energy and 256000 capacity as 16-bit limbs, with the bar drawn nearly empty for 5000/256000 and full for a buffer-only network, and a dropped storage disk (all three families) and storage block survive sixty ticks in lava while a storage part and a vanilla diamond are destroyed, and clearing each of the port's three carried item tags takes only its own family's disk while the other two families and a part stay, and all ten ids of each tag are consumed by its clear, and all 31 carried block loot tables drop their own block for a pickaxe and nothing for a bare hand, and all 60 fire-resistant declarations survive sixty ticks in lava with exactly one parsed entity of their own id while a part and a vanilla diamond are destroyed, and all 28 non-fire-resistant declarations are destroyed after sixty ticks in lava with zero parsed entities of their own id while a declared 64k energy storage disk survives as the positive control, and all 30 storage blocks carry their stored Amount onto their own item when broken and restore it over the tier's declared capacity when placed back while a fresh block places 0, and all 30 storage disks carry their stored amount into the refinedtypes:stored component in the parent's drive, out of the drive and back in again, restoring <amount>/<capacity> over the tier's declared capacity while a fresh disk reads 0, and one network holding both a 64k energy storage disk and a 64k energy storage block sums their capacity (128000), takes one shared 100000 deposit, and drains the persisted disk+block sum by exactly the usage over the replies' ticks with no fall when the energizer is removed, and the Network Energizer's 1,000 FE buffer, drained to a mid charge, rides on its own item when broken with a pickaxe and restores on placement within a few ticks of drain while a fresh item places the default full buffer, and an Int payload restores 5000/256000, a Byte payload restores 64/256000, while a negative payload restores nothing (0/256000 on a fresh network) and its own drop carries no Amount, and a String payload is refused (0/256000)"
