# CJolt

Jolt Physics behind a small C interface (`include/CJolt.h`, `CJolt.cpp`).

| | |
|---|---|
| Source | https://github.com/jrouwe/JoltPhysics |
| Tag | `v5.7.0` |
| Commit | `cf16769bb0ede9c45d57d06068ff0689e9702f5c` |
| Licence | MIT, in `LICENSE` |

`Jolt/` is the folder of the same name at that commit, unmodified. To update it, replace the folder and `LICENSE`,
change this table, and run `swift test`.

`Package.swift` does what Jolt's CMake files would do. It leaves out the GPU back ends, which only serve hair.
`-O2` applies to debug builds too, because the engine is about ten times slower without it.
`JPH_CROSS_PLATFORM_DETERMINISTIC` and `-ffp-contract=off` make the same steps give the same result on every machine.
