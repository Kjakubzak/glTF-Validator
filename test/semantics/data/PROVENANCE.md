# Semantic-report fixtures

| File | Source (sample testbed, commit `e6686fc`) | Licence | SHA-256 |
|---|---|---|---|
| `proxy.glb` | `Assets/SampleAssets/Characters/proxy/proxy.glb` | CC0-1.0 (rig) + [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) (`Neutral_ID`, 100STYLE) | `927033f607c08ebb14e1f80db2ec8eb56c9d7cf0f8e2c6b8aeab97fb425acb6c` |
| `SC-FacePlus.glb` | `Assets/SampleAssets/Synthetic/SC-FacePlus.glb` (same bytes as `Characters/synthetic_face/synthetic_face.glb`) | CC0-1.0 | `77e6368d1809332af934b7fc8463b904ce9eeb1c3eabe7ea53e1db6fa3ca12e9` |
| `SC-Body.glb` | `Assets/SampleAssets/Synthetic/SC-Body.glb` | CC0-1.0 | `be57e740058d30ba5497169472b15f86f4339bf48e8a63143c44afafdca0791e` |
| `VH-Primitive.glb` | `Assets/SampleAssets/Synthetic/VH-Primitive.glb` | CC0-1.0 | `0f8c8497fc6f7ef4436d0f62df93ebec301ae1cba69d36a4bd11c622798d5a5f` |

The testbed lists all four as generated in code and dedicated to the public domain under CC0 1.0. `proxy.glb` also
carries one animation, `Neutral_ID`, retargeted from "The 100STYLE Dataset - Ian Mason" under CC BY 4.0 (trimmed,
resampled, retargeted). Keep that credit with any copy of the file.

`*.glb.default-report.json` are the reports the validator printed with `-o` (no `-s`) for these files at
`99ec6e6c`, before semantics mode existed. The command-line test compares today's default output with them byte for
byte.

`../goldens/*.semantics.json` are the shared `khr-character-semantics/1` goldens from the reference summariser
`x1_summary.py`. `valid_complete.semantics.json` was produced by the same script from
`test/ext/KHR_character/data/valid_complete.gltf`. The goldens for the large `pubchar` and `pubchar_arkit` files are
not committed: set `KHR_TESTBED_DIR` (the testbed's `Assets/SampleAssets/Characters` folder) and `KHR_GOLDENS_DIR`
(the shared goldens folder) to compare them.

`spec-lines-d854c22f.json` quotes each spec line the code or the report template cites, from the KHR_character family
READMEs at `d854c22fd66fab9140190823277fe36c91b4573f`. Regenerate it with `KHR_SPEC_DIR=<spec>/extensions/2.0/Khronos
dart run grinder spec-lines`.
