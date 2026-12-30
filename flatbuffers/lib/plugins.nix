# Language presets for `generate`. flatc has every code generator built in, so
# a preset is just flatc's flag for that language plus its usual defaults. Each
# takes `out` and `args` (extra flatc flags, appended), e.g.
#
#   plugins = [
#     (codegen.flatbuffers.plugins.go { out = "gen/go"; })
#     (codegen.flatbuffers.plugins.cpp { out = "gen/cpp"; args = [ "--gen-object-api" "--scoped-enums" ]; })
#   ];
#
# A raw spec is `{ out; args; }`, run as `flatc <args> -o <out> <files>`.
#
# Go, Java, Kotlin, C#, Python, and TypeScript lay out files by namespace
# (acme/Todo.go). C++, Rust, Swift, Dart, and the others write one file per
# schema file, named after it (todo_generated.h), in `out` itself, so schema
# files in different directories must have different names.
let
  preset =
    defaults:
    {
      out,
      args ? [ ],
    }:
    {
      inherit out;
      args = defaults ++ args;
    };
in
{
  cpp = preset [ "--cpp" ];
  csharp = preset [ "--csharp" ];
  dart = preset [ "--dart" ];
  go = preset [ "--go" ];
  java = preset [ "--java" ];
  kotlin = preset [ "--kotlin" ];
  kotlinKmp = preset [ "--kotlin-kmp" ];
  lobster = preset [ "--lobster" ];
  lua = preset [ "--lua" ];
  nim = preset [ "--nim" ];
  php = preset [ "--php" ];
  python = preset [ "--python" ];
  rust = preset [ "--rust" ];
  swift = preset [ "--swift" ];

  # TypeScript. `--gen-all` also generates the module's dependencies, because
  # flatc's namespace entry points (common.ts) re-export their files, which
  # would otherwise be missing.
  ts = preset [
    "--ts"
    "--gen-all"
  ];

  # A JSON Schema for each schema file, for validating JSON data. Every file
  # needs a `root_type`, so limit the module with `files` to those that have one.
  jsonschema = preset [ "--jsonschema" ];
}
