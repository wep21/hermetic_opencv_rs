# hermetic_opencv_rs

Rust + OpenCV example built entirely with Bazel:

- **[rules_rs](https://github.com/hermeticbuild/rules_rs)** — hermetic Rust toolchain + `crate.from_cargo` using `Cargo.lock` directly
- **[`opencv` BCR module](https://registry.bazel.build/modules/opencv)** — OpenCV 4.13 compiled from source by Bazel (no system OpenCV)
- **[`opencv` crate](https://crates.io/crates/opencv)** (twistedfall/opencv-rust) — full Rust bindings, generated at build time against the Bazel-built headers
- **[`llvm` module](https://registry.bazel.build/modules/llvm)** — hermetic clang/libc++/glibc-sysroot C++ toolchain

```sh
bazel run //:hermetic_opencv_rs
# Built against OpenCV 4.13.0
# Mean edge intensity: 5.10
# Wrote /tmp/hermetic_opencv_rs.png (15666 bytes)
```

The resulting binary statically links OpenCV, libpng, libjpeg-turbo, protobuf and
libc++ from Bazel modules; `ldd` shows only libc.

## How the `opencv` crate is wired to `@opencv`

The `opencv` crate's `build.rs` normally probes the *system* (pkg-config, cmake,
vcpkg) for an OpenCV installation, then generates bindings with libclang and
compiles C++ glue. Three pieces redirect all of that to the `@opencv` Bazel
module (see `crate.annotation(crate = "opencv", ...)` in `MODULE.bazel`):

1. **`//:opencv_include_tree`** (`opencv_include_tree.bzl`) — collects every
   header from `@opencv//:opencv`'s `CcInfo` (module headers *and* generated
   config headers like `cvconfig.h`) into one directory shaped like an
   installed OpenCV include dir. The crate's "environment" probe accepts it via
   `OPENCV_INCLUDE_PATHS`, with the other probes disabled
   (`OPENCV_DISABLE_PROBES`).

2. **Linking is left to Bazel** — `OPENCV_LINK_PATHS`/`OPENCV_LINK_LIBS` are
   set to empty strings (the probe requires them to be *set*, but discards
   empty entries and then emits no cargo link flags), while
   `deps = ["@opencv//:opencv"]` on the annotation makes Bazel link the real
   static archives with correct transitive deps (protobuf, abseil, libpng, zlib,
   ...). `CXXSTDLIB=""` stops the `cc` crate from injecting `-lstdc++`; the
   Bazel C++ toolchain links its own runtime (libc++).

3. **`inject_repo(crate, "opencv")` / `inject_repo(crate, "hermetic_opencv_rs")`**
   — make `@opencv` and the root repo (for `$(execpath //:opencv_include_tree)`)
   visible inside the generated crate repository.

The binding generator itself is a host tool: its `clang-sys` dependency loads
the host's libclang (`LIBCLANG_PATH`, plus
`allow_build_script_to_detect_nonhermetic_paths = True` on `clang-sys`). That
is the one non-hermetic input, and it only affects binding *generation* — every
compiled and linked artifact comes from Bazel modules.

## Files

| File | Purpose |
| --- | --- |
| `MODULE.bazel` | toolchains, `crate.from_cargo`, the `opencv` crate annotation |
| `opencv_include_tree.bzl` | header-tree rule feeding the crate's probe |
| `BUILD.bazel` | `opencv_include_tree` + `rust_binary` |
| `Cargo.toml` / `Cargo.lock` | `opencv = 0.99` with just `imgproc`+`imgcodecs` features |
| `src/main.rs` | draw → blur → Canny → PNG encode demo |

## Notes

- Enable more crate features (`dnn`, `objdetect`, `videoio`, ...) in
  `Cargo.toml` as needed — the `@opencv` build already contains those modules;
  regenerate `Cargo.lock` with `cargo generate-lockfile` after changes.
- First build compiles OpenCV + libc++ from source (~10 min); everything after
  is incremental.
