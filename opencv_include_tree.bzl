"""Materialize @opencv's public headers into one directory tree.

The `opencv` crate's build script probes an OpenCV *installation*: an include
directory containing `opencv2/core/version.hpp` and `opencv2/cvconfig.h`. The
@opencv Bazel module has no such directory: source headers live under
`modules/<m>/include/`, and the configuration headers (`cvconfig.h`,
`opencv2/opencv_modules.hpp`, ...) are generated files. This rule collects all
of them out of the target's CcInfo and lays them out like an installed OpenCV
include directory, suitable for OPENCV_INCLUDE_PATHS.
"""

load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")

def _dest_path(file):
    p = file.path

    # Generated headers live under bazel-out/<config>/bin/..., sources under
    # external/... directly. Reduce both to repo-root-relative paths.
    if p.startswith("bazel-out/"):
        idx = p.find("/bin/")
        if idx == -1:
            return None
        p = p[idx + len("/bin/"):]
    if p.startswith("external/"):
        p = p.split("/", 2)[2]

    # Virtual-include symlinks duplicate the source headers handled below.
    if "_virtual_includes/" in p:
        return None

    # modules/<m>/include/opencv2/... and include/opencv2/... -> opencv2/...
    idx = p.find("/include/opencv2/")
    if idx != -1:
        return p[idx + len("/include/"):]
    if p.startswith("include/"):
        return p[len("include/"):]

    # Private implementation headers are not part of the install surface.
    if "/src/" in p or p.startswith("3rdparty/"):
        return None

    # Generated root-package headers keep their place: cvconfig.h,
    # opencv2/opencv_modules.hpp, opencv_data_config.hpp, cv_cpu_config.h, ...
    return p

def _opencv_include_tree_impl(ctx):
    cc = ctx.attr.lib[CcInfo].compilation_context
    out = ctx.actions.declare_directory(ctx.attr.name)

    copies = {}
    for f in cc.headers.to_list():
        if not f.owner.repo_name.startswith("opencv"):
            continue
        dest = _dest_path(f)
        if dest == None or dest in copies:
            continue
        copies[dest] = f

        # An installed OpenCV has cvconfig.h inside opencv2/ as well; that is
        # where the opencv crate's probe looks for it.
        if dest == "cvconfig.h":
            copies["opencv2/cvconfig.h"] = f

    manifest = ctx.actions.declare_file(ctx.attr.name + ".manifest")
    ctx.actions.write(manifest, "".join([
        "{}\t{}\n".format(f.path, dest)
        for dest, f in copies.items()
    ]))

    ctx.actions.run_shell(
        inputs = depset(copies.values(), transitive = [depset([manifest])]),
        outputs = [out],
        command = """
set -euo pipefail
out="$1"; manifest="$2"
while IFS=$'\\t' read -r src dest; do
    mkdir -p "$out/$(dirname "$dest")"
    cp "$src" "$out/$dest"
done < "$manifest"
""",
        arguments = [out.path, manifest.path],
        mnemonic = "OpenCvIncludeTree",
        progress_message = "Materializing OpenCV include tree %{output}",
    )

    return [DefaultInfo(files = depset([out]))]

opencv_include_tree = rule(
    implementation = _opencv_include_tree_impl,
    attrs = {
        "lib": attr.label(
            providers = [CcInfo],
            mandatory = True,
            doc = "cc_library whose (transitive) OpenCV headers to materialize",
        ),
    },
)
