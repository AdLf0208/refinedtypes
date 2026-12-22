//! The game glue: registration, the block-entity payloads, the storage-disk component,
//! the parent's disk drive, the energizer's tick and the commands.
//!
//! The rules live in [`crate::runtime`], which has no `mod_api` types; this module only
//! reads the game, calls the runtime and writes the result back. The one thing it owns is
//! the shape of the saved payloads, because that shape is the game's (`Tag`/`Compound`).

use std::collections::HashMap;
use std::sync::{OnceLock, RwLock};

use mod_api::{
    self, BlockDropsEvent, BlockEntityEvent, BlockEntityPart, BlockEntityTickEvent,
    BlockEntityTicksEvent, BlockPart, ClientHost, Command, CommandArgumentValue, Component,
    Compound, Flow, Host, HostSide, HostTransaction, ItemKey, ItemPart, ItemStack, LevelHost,
    LevelSide, ModContainer, OnBlockPlacedByEvent, RegisterCommandsEvent, Registrar,
    RegistrationContext, RightClickBlockEvent, RunModCommandEvent, Screen, ScreenDrawEvent,
    ScreenEvent, ScreenTooltipEvent, ServerHost, Tag, Text,
};

use crate::runtime::{
    self, Capacity, Energizer, Family, Holding, IdKind, Node, Store, Totals, Variant, network,
};

/// The block-entity type this mod declares, over its 31 blocks.
const BE_TYPE: &str = "refinedtypes:node";
/// The item component that carries a storage disk's amount.
const COMPONENT: &str = "refinedtypes:stored";
/// The vanilla component that moves a block entity's saved data on its own item
/// (`BlockItem.updateCustomBlockEntityTag` / `applyComponentsFromItemStack`), tagged with
/// the block entity type's id.
const BLOCK_ENTITY_DATA: &str = "minecraft:block_entity_data";
/// The saved key of a storage block's amount.
const AMOUNT_KEY: &str = "Amount";
/// The saved keys of the energizer's state.
const BUFFER_KEY: &str = "Buffer";
const ACTIVE_KEY: &str = "Active";
/// The parent's disk drive, and the slot count it declares (`ports/refinedstorage`).
const DRIVE: &str = "refinedstorage:disk_drive";
const DRIVE_SLOTS: u32 = 9;

// --- registration ----------------------------------------------------------

/// Every block id the one block-entity type covers: the 30 storage blocks and the
/// energizer, exactly as the content declares them.
fn block_ids() -> Vec<String> {
    let mut ids: Vec<String> = Family::ALL
        .into_iter()
        .flat_map(|family| {
            (0..Variant::TIERS)
                .filter_map(move |tier| Variant::new(family, tier))
                .map(|variant| variant.id(IdKind::Block))
        })
        .collect();
    ids.push(ENERGIZER_BLOCK.to_owned());
    ids
}

/// The energizer's block id (it is not a storage tier).
const ENERGIZER_BLOCK: &str = "refinedtypes:network_energizer";
/// The menu type the energizer's container opens (`data/refinedtypes/horizon/menu/energizer.json`).
const ENERGIZER_MENU: &str = "refinedtypes:energizer";
/// Where upstream's `NetworkEnergizerScreen` puts its energy bar, in GUI pixels from the
/// screen's top left (`new EnergyProgressWidget(leftPos + 80, topPos + 20, 16, 70, …)`).
const BAR_AT: [f32; 2] = [80.0, 20.0];
const BAR_SIZE: [f32; 2] = [16.0, 70.0];

/// Declare the block-entity type and attach the Part to it.
pub(crate) fn register(registrar: &mut dyn Registrar, _cx: &RegistrationContext) {
    let ids = block_ids();
    let borrowed: Vec<&str> = ids.iter().map(String::as_str).collect();
    let kind = registrar
        .block_entity_type(BE_TYPE)
        .blocks(&borrowed)
        .build();
    registrar
        .block_entity_part(&kind, NodePart)
        .expect("one Part per block-entity type");
    // Every block's own item, for the drop hook, and the Part that gives a placed block the
    // amount its item carried: the 30 storage blocks' amount, and the energizer's buffer.
    for id in &ids {
        let item = registrar.item_key(id);
        remember_item(id, item);
        match Node::from_block(id) {
            Some(Node::Storage(_)) => registrar.item_part(item, StorageItem),
            Some(Node::Energizer) => registrar.item_part(item, EnergizerItem),
            _ => {}
        }
    }
    // The energizer's menu: the mod's only menu (upstream's
    // `NetworkEnergizerContainerMenu`, declared in `Menus`), which the engine opens when the
    // block is used. Upstream has no item slots in it — only the energy readout and the
    // player's inventory — but a menu type at this pin declares at least one container slot,
    // so it declares one and the screen hides it (`Screen::slots`), which also keeps it out
    // of the server's menu (`native_hidden_slots`).
    let energizer = registrar.block_key(ENERGIZER_BLOCK);
    #[expect(
        clippy::needless_update,
        reason = "the update is for a field a later game build may add"
    )]
    let container = ModContainer {
        slots: 1,
        // No hopper reaches an energizer: it holds nothing.
        faces: [
            Vec::new(),
            Vec::new(),
            Vec::new(),
            Vec::new(),
            Vec::new(),
            Vec::new(),
        ],
        inputs: Vec::new(),
        outputs: Vec::new(),
        menu: Some(ENERGIZER_MENU.to_owned()),
        ..ModContainer::default()
    };
    registrar.block_container(&energizer, container);
}

/// The disk's component: the amount it carries.
pub(crate) fn register_component_types(event: &mut mod_api::ComponentTypesEvent<'_>) {
    event.types.push(COMPONENT.to_owned());
}

// --- the saved payloads ----------------------------------------------------

/// The payload of a storage block: the amount it holds.
fn save_amount(amount: u64) -> Compound {
    compound([(AMOUNT_KEY, Tag::Long(amount as i64))])
}

/// The amount a saved payload holds, 0 when it holds none or the wrong type.
///
/// Any integer tag counts, as vanilla's `NbtUtils.getLong` accepts every numeric type: a
/// payload written by hand in SNBT may name an `Int` or a `Byte`, not only our own `Long`.
fn saved_amount(payload: &Compound) -> u64 {
    saved_value(payload, AMOUNT_KEY).unwrap_or(0)
}

/// An integer tag's non-negative value, whatever integer type it is.
fn saved_value(payload: &Compound, key: &str) -> Option<u64> {
    match lookup(payload, key) {
        Some(Tag::Long(value)) => u64::try_from(*value).ok(),
        Some(Tag::Int(value)) => u64::try_from(*value).ok(),
        Some(Tag::Byte(value)) => u64::try_from(*value).ok(),
        _ => None,
    }
}

/// The buffer an energizer's saved payload holds. A payload that never ran a tick holds a
/// freshly placed energizer's full buffer, which is what [`load_energizer`] answers too.
fn saved_buffer(payload: &Compound) -> u64 {
    saved_value(payload, BUFFER_KEY).unwrap_or(runtime::ENERGIZER_BUFFER)
}

/// A compound from string keys: the API's `Tag::compound` is the only route to one without
/// naming `JavaString`, which the launcher provides no crate for.
fn compound<const N: usize>(entries: [(&'static str, Tag); N]) -> Compound {
    match Tag::compound(entries) {
        Tag::Compound(compound) => compound,
        _ => Compound::new(),
    }
}

/// A key of a compound, found by its text.
fn lookup<'a>(payload: &'a Compound, key: &str) -> Option<&'a Tag> {
    payload
        .iter()
        .find(|(name, _)| name.to_string_lossy() == key)
        .map(|(_, tag)| tag)
}

/// The energizer's payload: its buffer and whether it covered the last tick's usage.
fn save_energizer(energizer: &Energizer) -> Compound {
    compound([
        (BUFFER_KEY, Tag::Long(energizer.buffer() as i64)),
        (
            ACTIVE_KEY,
            Tag::Byte(if energizer.active() { 1 } else { 0 }),
        ),
    ])
}

/// The energizer an entity's payload describes; a fresh one when it has none.
///
/// The buffer is read through [`saved_buffer`], the same reader as the info line and the
/// placement Part: an `Int` or `Byte` payload a player may write restores as it was
/// placed instead of being reset to the default 1,000 by the first tick.
fn load_energizer(payload: &Compound) -> Energizer {
    let active = matches!(lookup(payload, ACTIVE_KEY), Some(Tag::Byte(1)));
    Energizer::with_state(saved_buffer(payload), active)
}

// --- the storage disk's component -----------------------------------------

/// A storage disk's amount, in the disk item's own component.
struct StoredAmount;

impl Component for StoredAmount {
    type Value = u64;

    fn id(&self) -> &str {
        COMPONENT
    }

    fn decode(&self, value: &Tag) -> Option<Self::Value> {
        match value {
            Tag::Long(amount) => u64::try_from(*amount).ok(),
            _ => None,
        }
    }

    fn encode(&self, value: Self::Value) -> Tag {
        Tag::Long(value as i64)
    }
}

/// What a disk item holds, 0 when it has no component yet.
fn disk_amount(stack: &ItemStack) -> u64 {
    stack.get(&StoredAmount).unwrap_or(0)
}

/// Write a disk item's amount (a zero amount drops the component).
fn set_disk_amount(stack: &mut ItemStack, amount: u64) {
    if amount == 0 {
        stack.remove(&StoredAmount);
        return;
    }
    let _ = stack.set(&StoredAmount, amount);
}

/// The variant and kind an item id names, when it is a storage disk.
fn disk_of(id: &str) -> Option<Variant> {
    Variant::from_id(id)
        .filter(|(_, kind)| *kind == IdKind::Disk)
        .map(|(variant, _)| variant)
}

// --- the storage block's own item -----------------------------------------

/// `minecraft:block_entity_data`, as a component a stack's payload is read from.
struct BlockEntityData;

impl Component for BlockEntityData {
    type Value = Compound;

    fn id(&self) -> &str {
        BLOCK_ENTITY_DATA
    }

    fn decode(&self, value: &Tag) -> Option<Self::Value> {
        match value {
            Tag::Compound(data) => Some(data.clone()),
            _ => None,
        }
    }

    fn encode(&self, value: Self::Value) -> Tag {
        Tag::Compound(value)
    }
}

/// The `minecraft:block_entity_data` payload a stack carries, if it carries one.
fn payload_of(stack: &ItemStack) -> Option<Compound> {
    stack.get(&BlockEntityData)
}

/// The `minecraft:block_entity_data` patch a broken block's own item carries: `key`'s
/// amount, tagged with the block entity type's id (the engine loads a payload only when its
/// `id` names the block entity it is placed as).
///
/// **Only that one value.** The engine spills a container's stacks as their own item
/// entities when the block is removed, so a payload that also carried `Items` would put every
/// stack in the world twice (HANDOVER §9m). These blocks declare no container, and the payload
/// is built fresh from the amount, so nothing else rides on the drop.
fn carried_patch(key: &'static str, amount: u64) -> Compound {
    let payload = compound([
        ("id", Tag::String(BE_TYPE.into())),
        (key, Tag::Long(i64::try_from(amount).unwrap_or(i64::MAX))),
    ]);
    compound([(BLOCK_ENTITY_DATA, Tag::Compound(payload))])
}

/// The block items, resolved once at registration: `block_drops` runs with a read-only level
/// host, which cannot name an item, so the drop is matched by the key remembered here.
static ITEMS: OnceLock<RwLock<HashMap<String, ItemKey>>> = OnceLock::new();

/// The block-to-item table, a poisoned lock treated as a table (a panic elsewhere must not
/// turn every later break into a no-op).
fn items() -> &'static RwLock<HashMap<String, ItemKey>> {
    ITEMS.get_or_init(|| RwLock::new(HashMap::new()))
}

/// Remember the item a block's own drop resolves to (registration time).
fn remember_item(block: &str, item: ItemKey) {
    items()
        .write()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
        .insert(block.to_owned(), item);
}

/// The item key of the block `block` names, once [`remember_item`] ran.
fn item_of(block: &str) -> Option<ItemKey> {
    items()
        .read()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
        .get(block)
        .copied()
}

/// The item half of a storage block: a placed block takes the amount its item carried,
/// clamped into its tier (a payload a player doctored past the tier gives the tier's
/// capacity). The engine's own placement path cannot do this for a mod block entity —
/// `block_entity_item::place` merges `minecraft:block_entity_data` through `canonical()`,
/// which answers `None` for a type it does not know — so this Part is what restores it.
pub(crate) struct StorageItem;

#[mod_api::horizon_part]
impl ItemPart for StorageItem {
    fn on_block_placed_by(&self, host: &mut dyn ServerHost, event: &mut OnBlockPlacedByEvent<'_>) {
        let Some(payload) = payload_of(event.stack) else {
            return;
        };
        let asked = saved_amount(&payload);
        let Some(Node::Storage(variant)) = node_at(host, event.pos) else {
            return;
        };
        let wanted = runtime::restored(variant.capacity(), asked);
        let Some(level) = host.level(host.dimension()) else {
            return;
        };
        let Some(entity) = host.block_entity(level, event.pos) else {
            return;
        };
        let current = entity
            .data(host)
            .map(|saved| saved_amount(&saved))
            .unwrap_or(0);
        if current == wanted {
            return;
        }
        let _ = entity.merge_data(host, save_amount(wanted));
    }
}

/// The item half of the Network Energizer: a placed energizer takes the buffer its item
/// carried, clamped to the 1,000 FE buffer. The same Part route and the same reason as
/// [`StorageItem`] — the engine's placement path cannot merge a mod block entity's payload.
pub(crate) struct EnergizerItem;

#[mod_api::horizon_part]
impl ItemPart for EnergizerItem {
    fn on_block_placed_by(&self, host: &mut dyn ServerHost, event: &mut OnBlockPlacedByEvent<'_>) {
        let Some(payload) = payload_of(event.stack) else {
            return;
        };
        let Some(asked) = saved_value(&payload, BUFFER_KEY) else {
            return;
        };
        if node_at(host, event.pos) != Some(Node::Energizer) {
            return;
        }
        let wanted = runtime::energizer_restored(asked);
        let Some(level) = host.level(host.dimension()) else {
            return;
        };
        let Some(entity) = host.block_entity(level, event.pos) else {
            return;
        };
        let current = entity
            .data(host)
            .map(|saved| saved_buffer(&saved))
            .unwrap_or(runtime::ENERGIZER_BUFFER);
        if current == wanted {
            return;
        }
        // The buffer alone: `Active` is the tick's own derived property, recomputed on the
        // next tick.
        let _ = entity.merge_data(host, save_buffer(wanted));
    }
}

/// The energizer payload a placement merges: the buffer alone.
fn save_buffer(buffer: u64) -> Compound {
    compound([(
        BUFFER_KEY,
        Tag::Long(i64::try_from(buffer).unwrap_or(i64::MAX)),
    )])
}

/// `block_drops`: a broken storage block's own item carries the amount the block held, and a
/// broken Network Energizer's carries its buffer, so placing the item gives the block that
/// amount back (upstream's `AbstractStorageContainerBlockItem` for the storage blocks; the
/// energizer's buffer is the port's storage-form symmetry, recorded in `notes.md`).
///
/// The event is built before the removal, so `level.block_entity_data` is the block entity's
/// snapshot with the amount still in it (HANDOVER §9m), and the payload is rebuilt from the
/// amount alone rather than copied from the snapshot.
pub(crate) fn on_block_drops(level: &dyn LevelHost, event: &mut BlockDropsEvent<'_>) -> Flow {
    let Some(block) = level.state_block(event.state) else {
        return Flow::Continue;
    };
    let Some(entity) = event.block_entity else {
        return Flow::Continue;
    };
    let payload = level.block_entity_data(entity);
    let patch = if block == ENERGIZER_BLOCK {
        // The buffer is the energizer's storage, and a payload that never ticked holds a
        // fresh energizer's full buffer.
        let buffer = payload
            .as_ref()
            .map(saved_buffer)
            .unwrap_or(runtime::ENERGIZER_BUFFER);
        let Some(buffer) = runtime::energizer_carried(buffer) else {
            return Flow::Continue;
        };
        carried_patch(BUFFER_KEY, buffer)
    } else {
        let Some((variant, IdKind::Block)) = Variant::from_id(block) else {
            return Flow::Continue;
        };
        let amount = payload.as_ref().map(saved_amount).unwrap_or(0);
        let Some(amount) = runtime::carried(variant.capacity(), amount) else {
            return Flow::Continue;
        };
        carried_patch(AMOUNT_KEY, amount)
    };
    let Some(item) = item_of(block) else {
        return Flow::Continue;
    };
    for drop in event.drops.iter_mut() {
        if drop.stack.item() == item {
            let _ = drop.stack.apply_components(&patch);
        }
    }
    Flow::Continue
}

// --- reading the world -----------------------------------------------------

/// The id of the loaded block at `pos`, none when the chunk is not loaded.
fn block_id_at(host: &dyn Host, pos: [i32; 3]) -> Option<String> {
    let level = host.level(host.dimension())?;
    if !level.is_loaded(host, pos) {
        return None;
    }
    level.block(host, pos).map(|block| block.id(host))
}

/// The node the loaded block at `pos` is.
fn node_at(host: &dyn Host, pos: [i32; 3]) -> Option<Node> {
    block_id_at(host, pos).and_then(|id| Node::from_block(&id))
}

/// The network the block at `start` belongs to, read from the loaded level.
fn network_at(host: &dyn Host, start: [i32; 3]) -> runtime::Network {
    network(start, |pos| node_at(host, pos))
}

/// Where one typed storage lives, so a change can be written back to it.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Site {
    /// One of the add-on's storage blocks.
    Storage([i32; 3]),
    /// A disk in one slot of the parent's disk drive.
    Drive { drive: [i32; 3], slot: u32 },
}

/// One typed storage on the network, with the place it lives.
#[derive(Clone, Copy, Debug)]
struct Found {
    variant: Variant,
    store: Store,
    at: Site,
}

impl Found {
    fn holding(self) -> Holding {
        Holding::new(self.variant, self.store.stored())
    }
}

/// Every typed storage the network has: its storage blocks, then the disks in its drives.
fn holdings(host: &dyn Host, net: &runtime::Network) -> Vec<Found> {
    let mut found: Vec<Found> = net
        .storages()
        .into_iter()
        .map(|(pos, variant)| Found {
            variant,
            store: Store::with_stored(variant.capacity(), block_amount(host, pos)),
            at: Site::Storage(pos),
        })
        .collect();
    for drive in net.drives() {
        found.extend(drive_disks(host, drive));
    }
    found
}

/// A storage block's amount from its saved payload.
fn block_amount(host: &dyn Host, pos: [i32; 3]) -> u64 {
    let Some(level) = host.level(host.dimension()) else {
        return 0;
    };
    let Some(entity) = host.block_entity(level, pos) else {
        return 0;
    };
    entity
        .data(host)
        .map(|payload| saved_amount(&payload))
        .unwrap_or(0)
}

/// The add-on's storage disks in one of the parent's drives.
fn drive_disks(host: &dyn Host, drive: [i32; 3]) -> Vec<Found> {
    let Some(level) = host.level(host.dimension()) else {
        return Vec::new();
    };
    let Some(entity) = host.block_entity(level, drive) else {
        return Vec::new();
    };
    let mut found = Vec::new();
    for slot in 0..DRIVE_SLOTS {
        let Ok(Some(stack)) = entity.item_slot(host, slot) else {
            continue;
        };
        let Some(variant) = disk_of(&stack.item().id(host)) else {
            continue;
        };
        found.push(Found {
            variant,
            store: Store::with_stored(variant.capacity(), disk_amount(&stack)),
            at: Site::Drive { drive, slot },
        });
    }
    found
}

/// Write one storage's amount back where it lives. A disk the network changed goes back
/// into its slot, so the item carries the amount; a block's payload is merged.
fn write_back(host: &mut dyn ServerHost, found: &Found) {
    let amount = found.store.stored();
    match found.at {
        Site::Storage(pos) => {
            let Some(level) = host.level(host.dimension()) else {
                return;
            };
            let Some(entity) = host.block_entity(level, pos) else {
                return;
            };
            let _ = entity.merge_data(host, save_amount(amount));
        }
        Site::Drive { drive, slot } => {
            let Some(level) = host.level(host.dimension()) else {
                return;
            };
            let Some(entity) = host.block_entity(level, drive) else {
                return;
            };
            let Ok(Some(mut stack)) = entity.item_slot(host, slot) else {
                return;
            };
            set_disk_amount(&mut stack, amount);
            let _ = host.transaction(|host, tx| entity.set_item_slot(host, tx, slot, Some(stack)));
        }
    }
}

// --- the Part: the 31 blocks ----------------------------------------------

/// The colour of the menu bar's fill, `0xAARRGGBB`: the green of upstream's
/// `textures/gui/sprites/widget/energy_progress_bar.png`, which the content carries.
const ENERGY_COLOR: u32 = 0xFF5AD35A;

/// The energizer menu's data slots for the state a tick left: the network's stored energy
/// and the capacity it is measured against.
///
/// Upstream's `NetworkEnergizerBlockEntity.getStored` falls back to the node's own buffer
/// when the network holds nothing, so this does too; the capacity is the network's real one
/// (upstream passes the stored amount as the capacity, which makes the bar always full —
/// `getCapacity`'s own comment says it is because it cannot find the disks' capacity; this
/// port can, so the bar is a gauge). A capacity below the amount shown is raised to it, so
/// a network powered by the buffer alone still draws a full bar.
fn menu_readout(energizer: &Energizer, found: &[Found], online: bool) -> Vec<i32> {
    if !online {
        // Upstream's network node is inactive without a controller, and its menu
        // getters answer 0 then: the buffer is a kick-start for an online network,
        // not a readout on a dead one.
        return runtime::menu_slots(0, 0);
    }
    let holdings: Vec<Holding> = found.iter().map(|entry| entry.holding()).collect();
    let energy = runtime::totals(&holdings)[Family::Energy.index()];
    let stored = if energy.stored > 0 {
        energy.stored
    } else {
        energizer.buffer()
    };
    let capacity = runtime::menu_capacity(energy.capacity).max(stored);
    runtime::menu_slots(stored, capacity)
}

/// The Part of the mod's one block-entity type. It distinguishes the blocks by their id.
struct NodePart;

#[mod_api::horizon_part]
impl BlockPart for NodePart {}

#[mod_api::horizon_part]
impl BlockEntityPart for NodePart {
    /// Every node block gets a block entity with empty saved data.
    fn block_entity(
        &self,
        _level: LevelSide<'_>,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    /// Only the energizer works per tick; a storage block changes when something writes it.
    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = Node::from_block(event.block) == Some(Node::Energizer);
    }

    /// One server tick of the energizer: draw the network's usage, then say whether it was
    /// covered, and leave the menu's readout in its data slots.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        if node_at(host, event.pos) != Some(Node::Energizer) {
            return;
        }
        let pos = event.pos;
        let mut energizer = load_energizer(&event.entity.nbt);
        let net = network_at(host, pos);
        let online = net.online();
        let usage = if online { net.usage() } else { 0 };
        let mut found = if online {
            holdings(host, &net)
        } else {
            Vec::new()
        };
        let available = energy_available(&found);
        let draw = energizer.tick(usage, available);
        if draw.from_storage > 0 {
            draw_from(host, &mut found, draw.from_storage);
        }
        // The state is the payload's, so it survives a save and a reload.
        event.entity.nbt = save_energizer(&energizer);
        // The property is the block's own state, read back and written only when it
        // differs: a payload that still remembers "active" from before an offline break
        // must not keep the block inactive after the controller returns.
        let wanted = runtime::active_property(energizer.active(), online);
        let shown = host
            .level(host.dimension())
            .and_then(|level| level.block_property(host, pos, "active"));
        if runtime::property_stale(shown.as_deref(), wanted) {
            host.set_block_property(pos, "active", wanted);
        }
        // The menu's readout, as the tick left it: the network's stored energy and the
        // capacity it is measured against. Upstream's `getStored` falls back to the
        // energizer's own buffer when the network holds nothing, and so does this; the
        // capacity is the network's real one (upstream passes the stored amount, which is
        // the defect this port fixes). Written only when it changed: a write marks the
        // block entity changed, and a readout that did not move is not a change.
        let readout = menu_readout(&energizer, &found, online);
        if event.entity.data != readout {
            event.entity.data = readout;
        }
    }

    /// The energizer's menu: 176 wide and 189 high, the player's inventory at 8/107 and the
    /// one declared container slot hidden, as upstream's `NetworkEnergizerContainerMenu`
    /// holds no item slots at all (`addPlayerInventory(playerInventory, 8, 107)`).
    fn screen(&self, _host: &dyn Host, event: &mut ScreenEvent<'_>) -> Option<Screen> {
        if Node::from_block(event.block) != Some(Node::Energizer) {
            return None;
        }
        Some(Screen {
            width: 176.0,
            height: 189.0,
            // The menu type declares one slot (a menu type needs one); the screen does not
            // place it, so the server's menu does not have it either.
            slots: vec![None],
            inventory_y: 107.0,
            inventory_x: 8.0,
            own_labels: false,
            own_background: false,
            ..Screen::default()
        })
    }

    /// The bar, filled bottom-up from the menu's data slots: upstream's
    /// `EnergyProgressWidget` (`progress * height`, drawn from the bottom).
    fn screen_draw(&self, _host: &dyn ClientHost, event: &mut ScreenDrawEvent<'_>) {
        if Node::from_block(event.block) != Some(Node::Energizer) {
            return;
        }
        let (stored, capacity) = runtime::menu_amounts(event.data);
        // `origin` is the screen's top-left in GUI pixels: the mod's own coordinates are
        // from there (`screen_click`'s `at` is too), not from the window's.
        let [ox, oy] = event.origin;
        let [x, y] = [ox + BAR_AT[0], oy + BAR_AT[1]];
        let [width, height] = BAR_SIZE;
        // The frame: the bar's own empty trough, so a network with nothing in it still
        // shows where the gauge is.
        event.draw.fill([x, y, width, height], 0xFF1B1B1B);
        let filled = (runtime::bar_fraction(stored, capacity) * f64::from(height)) as f32;
        if filled > 0.0 {
            // The fill is drawn from the bottom up, as upstream's sprite slice is.
            event
                .draw
                .fill([x, y + height - filled, width, filled], ENERGY_COLOR);
        }
    }

    /// The stored amount under the cursor over the bar, as upstream's
    /// `NetworkEnergizerEnergyInfo.createTooltip` prints it (`∞` for a creative store).
    fn screen_tooltip(&self, _host: &dyn ClientHost, event: &mut ScreenTooltipEvent<'_>) {
        if Node::from_block(event.block) != Some(Node::Energizer) {
            return;
        }
        let [x, y] = BAR_AT;
        let [width, height] = BAR_SIZE;
        let [at_x, at_y] = event.at;
        if at_x < x || at_x >= x + width || at_y < y || at_y >= y + height {
            return;
        }
        let (stored, _) = runtime::menu_amounts(event.data);
        event
            .lines
            .push(format!("Available: {}", runtime::formatted(stored)));
    }
}

/// What the network's energy storage holds together (a creative storage is always full).
/// How much of the network's energy the energizers may draw: every energy-family storage's
/// amount, summed.
fn energy_available(found: &[Found]) -> u64 {
    found
        .iter()
        .filter(|entry| entry.variant.family() == Family::Energy)
        .fold(0u64, |sum, entry| sum.saturating_add(entry.store.stored()))
}

/// Take `amount` from the network's energy storages, in order, writing each one back.
fn draw_from(host: &mut dyn ServerHost, found: &mut [Found], amount: u64) {
    let mut left = amount;
    for entry in found.iter_mut() {
        if left == 0 {
            break;
        }
        if entry.variant.family() != Family::Energy {
            continue;
        }
        let taken = entry.store.extract(left);
        if taken > 0 {
            left -= taken;
            write_back(host, entry);
        }
    }
}

// --- player interaction ----------------------------------------------------

/// A refinedtypes storage disk right-clicked onto the parent's disk drive goes into its
/// first free slot; every other click is left to the game and the parent.
pub(crate) fn on_right_click_block(
    host: HostSide<'_>,
    event: &mut RightClickBlockEvent<'_>,
) -> Flow {
    let HostSide::Server(host) = host else {
        return Flow::Continue;
    };
    let pos = event.click.pos;
    let block = block_id_at(host, pos);
    if block.as_deref() != Some(DRIVE) {
        return Flow::Continue;
    }
    let Some(held) = event.click.stack else {
        return Flow::Continue;
    };
    if disk_of(&held.item().id(host)).is_none() {
        return Flow::Continue;
    }
    let mut one = held.clone();
    let _ = one.set_count(1);
    if insert_into_drive(host, pos, one) {
        consume_held(host, event.click.player, held);
        tell(host, event.click.player, "Storage disk inserted.");
    } else {
        tell(host, event.click.player, "The disk drive is full.");
    }
    // Either way the click is the drive's: no menu opens behind a disk that was placed.
    Flow::Cancel
}

/// Put `one` in the drive's first free slot, in one transaction.
fn insert_into_drive(host: &mut dyn ServerHost, drive: [i32; 3], one: ItemStack) -> bool {
    let Some(level) = host.level(host.dimension()) else {
        return false;
    };
    let Some(entity) = host.block_entity(level, drive) else {
        return false;
    };
    let slot = (0..DRIVE_SLOTS).find(|slot| matches!(entity.item_slot(host, *slot), Ok(None)));
    let Some(slot) = slot else {
        return false;
    };
    host.transaction(|host, tx| entity.set_item_slot(host, tx, slot, Some(one)))
        .unwrap_or(false)
}

/// Take one item from the acting player's held stack (a disk moves into the drive, it is
/// not used, so creative mode keeps no free copy).
fn consume_held(host: &mut dyn ServerHost, uuid: u128, held: &ItemStack) {
    let Some(player) = host.player(uuid) else {
        return;
    };
    let Some(slot) = player.selected_slot(host) else {
        return;
    };
    let remaining = held.clone().split(1).remainder;
    let _ = player.set_inventory_slot(host, slot as u32, remaining);
}

fn tell(host: &mut dyn ServerHost, uuid: u128, line: &str) {
    if let Some(player) = host.player(uuid) {
        let _ = player.tell(host, Text::literal(line));
    }
}

// --- commands --------------------------------------------------------------

/// `/refinedtypes info|insert|menu` (`register_commands`).
pub(crate) fn on_register_commands(event: &mut RegisterCommandsEvent<'_>) {
    event
        .commands
        .push(Command::new("refinedtypes info <pos:block_pos>"));
    event.commands.push(Command::new(
        "refinedtypes insert <pos:block_pos> <family:word> <amount:integer>",
    ));
    event
        .commands
        .push(Command::new("refinedtypes menu <pos:block_pos>"));
}

/// The `/refinedtypes` commands' bodies (`run_mod_command`).
pub(crate) fn on_run_mod_command(
    host: &mut dyn ServerHost,
    event: &mut RunModCommandEvent<'_>,
) -> Flow {
    let [root, sub] = event.command.literals.as_slice() else {
        return Flow::Continue;
    };
    if root != "refinedtypes" {
        return Flow::Continue;
    }
    let Some(CommandArgumentValue::BlockPos(pos)) = event.command.argument("pos") else {
        feedback(
            host,
            "Usage: /refinedtypes <info|insert|menu> <x> <y> <z> [family] [amount]",
        );
        return Flow::Cancel;
    };
    let pos = *pos;
    match sub.as_str() {
        "info" => {
            info(host, pos);
            Flow::Cancel
        }
        "menu" => {
            menu(host, pos);
            Flow::Cancel
        }
        "insert" => {
            let family = match event.command.argument("family") {
                Some(CommandArgumentValue::String(name)) => Family::from_name(name),
                _ => None,
            };
            let amount = match event.command.argument("amount") {
                Some(CommandArgumentValue::Integer(amount)) => u64::try_from(*amount).ok(),
                _ => None,
            };
            match (family, amount) {
                (Some(family), Some(amount)) => insert(host, pos, family, amount),
                _ => feedback(
                    host,
                    "Usage: /refinedtypes insert <x> <y> <z> <energy|soul|source> <amount>",
                ),
            }
            Flow::Cancel
        }
        _ => Flow::Continue,
    }
}

fn feedback(host: &mut dyn ServerHost, line: &str) {
    let _ = host.commands().feedback(Text::literal(line));
}

/// `stored/capacity`, with `infinite` where a tier has no limit.
fn describe(totals: Totals) -> String {
    let stored = match totals.capacity {
        Capacity::Creative => "infinite".to_owned(),
        _ => totals.stored.to_string(),
    };
    let capacity = match totals.capacity {
        Capacity::Bounded(limit) => limit.to_string(),
        Capacity::Infinite | Capacity::Creative => "infinite".to_owned(),
    };
    format!("{stored}/{capacity}")
}

fn info(host: &mut dyn ServerHost, pos: [i32; 3]) {
    if node_at(host, pos).is_none() {
        feedback(host, "No Refined Storage network block there.");
        return;
    }
    let net = network_at(host, pos);
    let online = net.online();
    let found = holdings(host, &net);
    let sums = if online {
        runtime::totals(
            &found
                .iter()
                .map(|entry| entry.holding())
                .collect::<Vec<_>>(),
        )
    } else {
        runtime::totals(&[])
    };
    let usage = if online { net.usage() } else { 0 };
    let energizer = net
        .energizers()
        .first()
        .map(|at| {
            let Some(level) = host.level(host.dimension()) else {
                return Energizer::new();
            };
            let Some(entity) = host.block_entity(level, *at) else {
                return Energizer::new();
            };
            entity
                .data(host)
                .map(|payload| load_energizer(&payload))
                .unwrap_or_else(Energizer::new)
        })
        .unwrap_or_default();
    feedback(
        host,
        &format!(
            "Refined Types network at {},{},{}: {state} ({} storage, {} energizer, {} controller, {} drive, {} grid); energy {}; soul {}; source {}; usage {usage} FE/t; energizer {}/{} {activity}",
            pos[0],
            pos[1],
            pos[2],
            net.count(|node| matches!(node, Node::Storage(_))),
            net.energizers().len(),
            net.count(|node| *node == Node::Controller),
            net.drives().len(),
            net.count(|node| *node == Node::Grid),
            describe(sums[Family::Energy.index()]),
            describe(sums[Family::Soul.index()]),
            describe(sums[Family::Source.index()]),
            energizer.buffer(),
            runtime::ENERGIZER_BUFFER,
            activity = if energizer.active() {
                "active"
            } else {
                "inactive"
            },
            state = if online { "online" } else { "offline" },
        ),
    );
}

/// `/refinedtypes menu <pos>`: the menu's data slots and the amount they hold. The pin has
/// no control command for a menu's data slots (`ctl screen` reports the screen, its title and
/// its slots), so the leg reads them through the same accessor the menu's sync reads them
/// with (`block_entity_data_slots`, `ModBlockEntity.data`).
fn menu(host: &mut dyn ServerHost, pos: [i32; 3]) {
    if node_at(host, pos).is_none() {
        feedback(host, "No Refined Storage network block there.");
        return;
    }
    let Some(level) = host.level(host.dimension()) else {
        feedback(host, "No level is loaded.");
        return;
    };
    let Some(entity) = host.block_entity(level, pos) else {
        return;
    };
    let slots = entity.data_slots(host).unwrap_or_default();
    let (stored, capacity) = runtime::menu_amounts(&slots);
    let listed: Vec<String> = slots.iter().map(i32::to_string).collect();
    feedback(
        host,
        &format!(
            "Menu at {},{},{}: {} data slots [{}]; stored {}/{}",
            pos[0],
            pos[1],
            pos[2],
            slots.len(),
            listed.join(", "),
            runtime::formatted(stored),
            runtime::formatted(capacity),
        ),
    );
}

/// Deposit into the network's typed storage, in the order `holdings` returns: its storage
/// blocks, then the disks in its drives.
fn insert(host: &mut dyn ServerHost, pos: [i32; 3], family: Family, amount: u64) {
    if node_at(host, pos).is_none() {
        feedback(host, "No Refined Storage network block there.");
        return;
    }
    let net = network_at(host, pos);
    if !net.online() {
        feedback(host, "The network is offline: it has no controller.");
        return;
    }
    let mut found = holdings(host, &net);
    let mut left = amount;
    for entry in found.iter_mut() {
        if left == 0 {
            break;
        }
        if entry.variant.family() != family {
            continue;
        }
        let taken = entry.store.insert(left);
        if taken > 0 {
            left -= taken;
            write_back(host, entry);
        }
    }
    let accepted = amount - left;
    let totals = runtime::totals(
        &found
            .iter()
            .map(|entry| entry.holding())
            .collect::<Vec<_>>(),
    );
    if left == 0 {
        feedback(
            host,
            &format!(
                "Deposited {accepted} {}; the network now holds {}.",
                family.name(),
                describe(totals[family.index()])
            ),
        );
    } else {
        feedback(
            host,
            &format!(
                "The network took {accepted} of {amount} {}; it now holds {}.",
                family.name(),
                describe(totals[family.index()])
            ),
        );
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_menu_the_content_declares_is_the_one_the_code_fills() {
        // The menu type is a content file (the jar declares it in code, so `tools/carry.py`
        // generates it) and the data slots are the code's: if the two ever disagree, the
        // client gets a menu whose readout is cut short or padded with zeros.
        let declared = include_str!("../data/refinedtypes/horizon/menu/energizer.json");
        let compact: String = declared.chars().filter(|c| !c.is_whitespace()).collect();
        assert_eq!(
            compact,
            format!("{{\"data_slots\":{},\"slots\":1}}", runtime::MENU_SLOTS),
            "the declared menu type"
        );
    }

    #[test]
    fn an_offline_energizer_menu_reads_nothing_even_with_a_charged_buffer() {
        // Upstream's network node is inactive without a controller, and its menu
        // getters answer 0 then: the buffer is a kick-start for an online network,
        // not a readout on a dead one.
        let charged = Energizer::with_state(1_000, false);
        assert_eq!(
            menu_readout(&charged, &[], false),
            vec![0; runtime::MENU_SLOTS]
        );
    }

    #[test]
    fn a_block_amount_round_trips_through_its_payload() {
        assert_eq!(saved_amount(&save_amount(5_000)), 5_000);
        assert_eq!(saved_amount(&save_amount(0)), 0);
        assert_eq!(saved_amount(&Compound::new()), 0);
    }

    #[test]
    fn an_energizer_state_round_trips_through_its_payload() {
        let mut energizer = Energizer::new();
        energizer.tick(8, 0);
        let payload = save_energizer(&energizer);
        let loaded = load_energizer(&payload);
        assert_eq!(loaded.buffer(), energizer.buffer());
        assert_eq!(loaded.active(), energizer.active());
        // A payload with no buffer key is a fresh energizer.
        let fresh = load_energizer(&Compound::new());
        assert_eq!(fresh.buffer(), runtime::ENERGIZER_BUFFER);
        assert!(!fresh.active());
    }

    #[test]
    fn an_energizer_reads_its_buffer_from_every_integer_tag_a_payload_may_carry() {
        // Placement accepts Long/Int/Byte (`saved_value` in `EnergizerItem`), so the
        // tick's own load must read the same types: an Int 500 that places as 500 may
        // not be reset to the default 1,000 by the first tick.
        let loaded = |tag: Tag| load_energizer(&compound([(BUFFER_KEY, tag)])).buffer();
        assert_eq!(loaded(Tag::Long(500)), 500);
        assert_eq!(loaded(Tag::Int(500)), 500);
        assert_eq!(loaded(Tag::Byte(64)), 64);
        // No readable buffer is a fresh energizer, as before.
        assert_eq!(loaded(Tag::Long(-5)), runtime::ENERGIZER_BUFFER);
    }

    #[test]
    fn a_carried_payload_names_the_block_entity_type_and_the_amount_only() {
        let patch = carried_patch(AMOUNT_KEY, 5_000);
        // The drop carries vanilla's `minecraft:block_entity_data`, tagged with our type id.
        let Some(Tag::Compound(payload)) = lookup(&patch, BLOCK_ENTITY_DATA) else {
            panic!("the patch is the block entity data component: {patch:?}");
        };
        assert_eq!(saved_amount(payload), 5_000);
        assert_eq!(
            lookup(payload, "id"),
            Some(&Tag::String(BE_TYPE.into())),
            "the engine loads a payload only for the type its id names"
        );
        // The engine spills a container's stacks itself, so a payload must carry no `Items`
        // (HANDOVER §9m): this block has none, and the fresh payload proves it.
        assert!(lookup(payload, "Items").is_none());
    }

    #[test]
    fn an_energizer_payload_carries_the_buffer_and_reads_it_back() {
        let patch = carried_patch(BUFFER_KEY, 740);
        let Some(Tag::Compound(payload)) = lookup(&patch, BLOCK_ENTITY_DATA) else {
            panic!("the patch is the block entity data component: {patch:?}");
        };
        assert_eq!(saved_buffer(payload), 740);
        assert_eq!(lookup(payload, "id"), Some(&Tag::String(BE_TYPE.into())));
        assert!(lookup(payload, "Items").is_none());
        // A payload that never ran a tick holds a fresh energizer's full buffer, and a
        // doctored one is read as its integer tag says (clamped later, at placement).
        assert_eq!(saved_buffer(&Compound::new()), runtime::ENERGIZER_BUFFER);
        assert_eq!(
            saved_buffer(&compound([(BUFFER_KEY, Tag::Int(1_500))])),
            1_500
        );
        assert_eq!(
            saved_buffer(&compound([(BUFFER_KEY, Tag::Long(-5))])),
            runtime::ENERGIZER_BUFFER,
            "a negative buffer is no buffer: the fresh default stands"
        );
    }

    #[test]
    fn a_payloads_amount_is_read_from_any_integer_tag_a_player_may_write() {
        assert_eq!(
            saved_amount(&compound([("Amount", Tag::Long(5_000))])),
            5_000
        );
        // A payload written by hand in SNBT may name an int or a byte; both are that amount.
        assert_eq!(
            saved_amount(&compound([("Amount", Tag::Int(5_000))])),
            5_000
        );
        assert_eq!(saved_amount(&compound([("Amount", Tag::Byte(64))])), 64);
        // A negative amount, a wrong type and an absent key are no amount at all.
        assert_eq!(saved_amount(&compound([("Amount", Tag::Long(-5))])), 0);
        assert_eq!(
            saved_amount(&compound([("Amount", Tag::String("5".into()))])),
            0
        );
        assert_eq!(saved_amount(&Compound::new()), 0);
    }

    #[test]
    fn the_block_entity_type_covers_every_block_the_content_declares() {
        let ids = block_ids();
        assert_eq!(ids.len(), 31);
        assert!(
            ids.iter()
                .any(|id| id == "refinedtypes:64k_energy_storage_block")
        );
        assert!(
            ids.iter()
                .any(|id| id == "refinedtypes:2097152k_soul_storage_block")
        );
        assert!(
            ids.iter()
                .any(|id| id == "refinedtypes:8388608b_source_storage_block")
        );
        assert!(ids.iter().any(|id| id == ENERGIZER_BLOCK));
        // Every one is a node, and no node is missing from the list.
        for id in &ids {
            assert!(Node::from_block(id).is_some(), "{id}");
        }
    }
}
