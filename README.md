# nuf

Replace `buf.yaml`, `buf.gen.yaml`, and `buf.lock` with Nix.

nuf turns plain Nix values into buf v2 configuration inside the build sandbox, so no buf config files live in your repo. Builds, code generation, linting, breaking-change detection, and format checks are all ordinary derivations. Dependencies are pinned by `flake.lock` instead of the Buf Schema Registry.

## Usage

```nix
{
  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    nuf.url = "github:lucperkins/nuf";
    googleapis = { url = "github:googleapis/googleapis"; flake = false; };
  };

  outputs = inputs:
    let
      pkgs = inputs.nixpkgs.legacyPackages.aarch64-darwin;
      n = inputs.nuf.lib.mkNuf pkgs;

      api = n.module {
        name = "acme";
        src = ./proto;
        deps = [ (n.module { name = "googleapis"; src = inputs.googleapis; }) ];
        lint.use = [ "STANDARD" ];
        breaking.use = [ "FILE" ];
      };

      generated = n.generate {
        module = api;
        managed = {
          enabled = true;
          override = [ { fileOption = "go_package_prefix"; value = "example.com/acme/gen/go"; } ];
        };
        plugins = [
          { package = pkgs.protoc-gen-go; out = "gen/go"; opt = [ "paths=source_relative" ]; }
          { protocBuiltin = "python"; out = "gen/python"; }
        ];
      };
    in {
      packages.aarch64-darwin.image = n.image { module = api; };
      apps.aarch64-darwin.generate = { type = "app"; program = pkgs.lib.getExe (n.syncApp { inherit generated; }); };
      checks.aarch64-darwin = {
        lint = n.lint api;
        format = n.formatCheck api;
        generated = n.checkGenerated { inherit generated; src = inputs.self; };
      };
    };
}
```

You can also apply `inputs.nuf.overlays.default` to Nixpkgs and use `pkgs.nuf` in place of `inputs.nuf.lib.mkNuf pkgs`.

[`examples/basic`](./examples/basic) is a complete, standalone example flake: a TODO service implemented in Go, Python, and Rust, plus a TypeScript frontend, all generated from one schema. It includes plugins that aren't in Nixpkgs, such as [buffa](https://github.com/anthropics/buffa), built from pinned sources.

## From buf to nuf

| buf                                   | nuf                                                         |
| ------------------------------------- | ----------------------------------------------------------- |
| `buf.yaml` module entry               | `module { name; src; deps; excludes; lint; breaking; }`     |
| `buf.yaml` `deps` + `buf.lock`        | `deps = [ ... ]`, pinned by flake inputs                    |
| `buf.gen.yaml`                        | `generate { module; plugins; managed; }`                    |
| `buf build`                           | `image { module; format; excludeImports; ... }`             |
| `buf generate`                        | `nix run .#generate` via `syncApp`                          |
| `buf generate && git diff --exit-code`| `checkGenerated { generated; src; }`                        |
| `buf lint`                            | `lint module`                                               |
| `buf breaking --against ...`          | `breaking { module; against; }` (a module or an image)      |
| `buf format --diff --exit-code`       | `formatCheck module`                                        |
| `buf format --write`                  | `formatApp { paths; }`                                      |

Config attribute names use camelCase (`ignoreOnly`, `enumZeroValueSuffix`, `fileOption`, `includeImports`) and are converted to buf's snake_case. Values such as rule IDs and option names stay as buf spells them.

`syncApp` and `formatApp` write relative to the git root. If your flake lives in a subdirectory of its repo, pass `subdir = "path/to/flake";`.

To check for breaking changes against your main branch, add the branch as a flake input (`inputs.main = { url = "github:you/repo/main"; flake = false; };`) and pass `against = n.module { name = "acme"; src = "${main}/proto"; };`.

## Development

```shell
nix flake check
nix flake check ./examples/basic
```
