//! Refined Types for Horizon: FE, Source and Soul storage on a Refined Storage network.
//!
//! The mod is an add-on: its parent is Refined Storage, and its storage lives on the parent's
//! network — storage blocks add capacity to the component, storage disks sit in the parent's disk
//! drives, and the Network Energizer keeps the network supplied from the energy storage.
//!
//! [`runtime`] is the pure model (the families and their tiers, the stores, the network component,
//! the energizer's accounting); [`support`] is the game glue. See `notes.md` for the jar inventory,
//! the slice boundary, the deviations and the gaps.
mod runtime;
mod support;

use mod_api::{
    self, BlockDropsEvent, ComponentTypesEvent, Flow, Hooks, HostSide, LevelHost,
    RegisterCommandsEvent, Registrar, RegistrationContext, RightClickBlockEvent,
    RunModCommandEvent, ServerHost,
};

/// The mod holds no state of its own: a block's amount is its block-entity payload, a disk's is
/// its item component, and the energizer's is its payload, so everything survives a save.
#[derive(Default)]
struct Mod;

#[mod_api::horizon_mod]
impl Hooks for Mod {
    /// Declare the one block-entity type over the 31 blocks, and its Part.
    fn register(&self, registrar: &mut dyn Registrar, cx: &RegistrationContext) {
        support::register(registrar, cx);
    }

    /// The component a storage disk's amount travels in, before content loads.
    fn component_types(&self, _cx: &RegistrationContext, event: &mut ComponentTypesEvent<'_>) {
        support::register_component_types(event);
    }

    /// A storage disk right-clicked onto the parent's disk drive goes into its first free
    /// slot; every other click is the block's own.
    fn right_click_block(&self, host: HostSide<'_>, event: &mut RightClickBlockEvent<'_>) -> Flow {
        support::on_right_click_block(host, event)
    }

    /// A broken storage block's own item carries the amount the block held.
    fn block_drops(&self, level: &dyn LevelHost, event: &mut BlockDropsEvent<'_>) -> Flow {
        support::on_block_drops(level, event)
    }

    /// `/refinedtypes info|insert`.
    fn register_commands(&self, _host: &mut dyn ServerHost, event: &mut RegisterCommandsEvent<'_>) {
        support::on_register_commands(event);
    }

    /// The bodies of `/refinedtypes info|insert`.
    fn run_mod_command(
        &self,
        host: &mut dyn ServerHost,
        event: &mut RunModCommandEvent<'_>,
    ) -> Flow {
        support::on_run_mod_command(host, event)
    }
}

/// The declarations this package ships, and the one rule upstream states for them.
///
/// Upstream makes a **disk** and a **storage block** fire resistant
/// (`*StorageDiskItem`/`*StorageBlockBlockItem`: `new Item.Properties().stacksTo(1).fireResistant()`)
/// and leaves a **part** (`SimpleItem`) and the **Network Energizer**
/// (`NetworkNodeBlockItem` with `BlockConstants.PROPERTIES`) alone. At 26.3 that declaration is
/// the `minecraft:damage_resistant` component naming the `#minecraft:is_fire` damage tag — the
/// spelling vanilla's own `minecraft:netherite_ingot` uses in `items.json`, which the engine
/// reads as `ItemInfo.fire_resistant` and as `Items::resists_fire` for a stack. A test, not a
/// comment, because the declarations are generated (`tools/carry.py`) and a regenerated tree
/// that lost the component would otherwise ship silently.
#[cfg(test)]
mod declarations {
    use std::fs;
    use std::path::Path;

    /// What a fire-resistant declaration carries. Whitespace is stripped before comparing, so
    /// the assertion is about the component and its value, not about the file's indentation.
    const FIREPROOF: &str = r##""minecraft:damage_resistant":{"types":"#minecraft:is_fire"}"##;

    /// The declaration files under `data/refinedtypes/horizon/<dir>/`, name → whitespace-free text.
    fn declarations(dir: &str) -> Vec<(String, String)> {
        let root = Path::new(env!("CARGO_MANIFEST_DIR"))
            .join("data/refinedtypes/horizon")
            .join(dir);
        let mut files: Vec<(String, String)> = fs::read_dir(&root)
            .unwrap_or_else(|e| panic!("cannot read {}: {e}", root.display()))
            .map(|entry| entry.expect("a declaration entry").path())
            .filter(|path| path.extension().is_some_and(|ext| ext == "json"))
            .map(|path| {
                let name = path
                    .file_stem()
                    .expect("a declaration has a file stem")
                    .to_string_lossy()
                    .into_owned();
                let text = fs::read_to_string(&path)
                    .unwrap_or_else(|e| panic!("cannot read {}: {e}", path.display()));
                let flat: String = text.chars().filter(|c| !c.is_whitespace()).collect();
                (name, flat)
            })
            .collect();
        files.sort();
        files
    }

    #[test]
    fn the_disks_and_storage_blocks_declare_fire_resistance_and_nothing_else_does() {
        let items = declarations("item");
        let blocks = declarations("block");

        // The jar's families: 10 tiers × 3 families of disks and blocks, 9 parts per family (the
        // creative tier ships no part), and the one energizer.
        let (disks, parts): (Vec<_>, Vec<_>) = items
            .iter()
            .partition(|(name, _)| name.ends_with("_storage_disk"));
        let (storage_blocks, others): (Vec<_>, Vec<_>) = blocks
            .iter()
            .partition(|(name, _)| name.ends_with("_storage_block"));
        assert_eq!(disks.len(), 30, "storage disks in the tree");
        assert_eq!(parts.len(), 27, "storage parts in the tree");
        assert_eq!(storage_blocks.len(), 30, "storage blocks in the tree");
        assert_eq!(
            others.len(),
            1,
            "the one block that is not a storage block: {:?}",
            others
                .iter()
                .map(|(name, _)| name.as_str())
                .collect::<Vec<_>>()
        );
        assert_eq!(others[0].0, "network_energizer");

        for (name, text) in disks.iter().chain(storage_blocks.iter()) {
            assert!(
                text.contains(FIREPROOF),
                "{name} does not declare {FIREPROOF} (upstream: `Item.Properties::fireResistant`)"
            );
        }
        for (name, text) in parts.iter().chain(others.iter()) {
            assert!(
                !text.contains("damage_resistant"),
                "{name} declares fire resistance, which upstream gives neither a part \
                 (`SimpleItem`) nor the Network Energizer (`NetworkNodeBlockItem`)"
            );
        }
    }
}

/// The recipe family this package carries, and the one jar recipe this pin cannot load.
///
/// `tools/carry.py` converts the jar's recipes to the 26.3 dialect and drops one it cannot
/// make load: `part/64b_source_storage_part.json` names `ars_nouveau:magebloom_fiber`, and
/// Ars Nouveau is not ported. A carried recipe is dead data unless the game crafts it
/// (`tools/recipe_check.py` does that in game); this test is the static half, so a tree
/// regenerated without a recipe fails here instead of shipping silently.
#[cfg(test)]
mod recipes {
    use std::fs;
    use std::path::{Path, PathBuf};

    /// The jar ships 109 recipes; one cannot load at this pin (see the module doc).
    const CARRIED: usize = 108;

    fn recipe_root() -> PathBuf {
        Path::new(env!("CARGO_MANIFEST_DIR")).join("data/refinedtypes/recipe")
    }

    /// `fs::read_dir` with the failure that names the directory.
    fn read_dir(dir: &Path) -> fs::ReadDir {
        match fs::read_dir(dir) {
            Ok(entries) => entries,
            Err(e) => panic!("cannot read {}: {e}", dir.display()),
        }
    }

    /// Every `.json` under the recipe root, in a stable order.
    fn recipe_files(root: &Path) -> Vec<PathBuf> {
        let mut files = Vec::new();
        let mut todo = vec![root.to_path_buf()];
        while let Some(dir) = todo.pop() {
            for entry in read_dir(&dir) {
                let path = entry.expect("a recipe entry").path();
                if path.is_dir() {
                    todo.push(path);
                } else if path.extension().is_some_and(|ext| ext == "json") {
                    files.push(path);
                }
            }
        }
        files.sort();
        files
    }

    #[test]
    fn the_recipe_table_is_complete() {
        let files = recipe_files(&recipe_root());
        let names: Vec<_> = files.iter().map(|path| path.file_name()).collect();
        assert_eq!(
            files.len(),
            CARRIED,
            "carried recipes (the jar has 109; 64b_source_storage_part cannot load without \
             Ars Nouveau): {names:?}"
        );
    }

    #[test]
    fn the_energizer_recipe_is_the_jars() {
        let path = recipe_root().join("network_energizer.json");
        let text = match fs::read_to_string(&path) {
            Ok(text) => text,
            Err(e) => panic!("cannot read {}: {e}", path.display()),
        };
        let flat: String = text.chars().filter(|c| !c.is_whitespace()).collect();
        // The jar: shaped CCC/CIC/CCC, eight copper blocks around one interface,
        // one energizer out.
        for want in [
            r#""type":"minecraft:crafting_shaped""#,
            r#""pattern":["CCC","CIC","CCC"]"#,
            r#""C":"minecraft:copper_block""#,
            r#""I":"refinedstorage:interface""#,
            r#""result":{"id":"refinedtypes:network_energizer"}"#,
        ] {
            assert!(
                flat.contains(want),
                "network_energizer.json does not carry {want}: {flat}"
            );
        }
    }
}
