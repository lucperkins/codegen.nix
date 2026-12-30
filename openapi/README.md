# <img src="https://github.com/OAI.png?size=80" width="40" height="40" alt="" align="texttop"> OpenAPI

Part of [codegen.nix](../README.md).
You can find this flake on FlakeHub at [`lucperkins/codegen-openapi`](https://flakehub.com/flake/lucperkins/codegen-openapi).

```nix
{
  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    codegen.url = "https://flakehub.com/f/lucperkins/codegen-openapi/0.1";
  };

  outputs = inputs: {
    # Your outputs here
  };
}
```

codegen.nix runs the usual open source [OpenAPI](https://www.openapis.org) tools as derivations and writes each tool's config file from Nix: the [openapi-generator](https://openapi-generator.tech) config, `oapi-codegen.yaml` for [oapi-codegen](https://github.com/oapi-codegen/oapi-codegen), the [openapi-python-client](https://github.com/openapi-generators/openapi-python-client) config, and `.spectral.yaml`.
Specs can be one file or several, joined with relative `$ref`s.

## Usage

With the `codegen` input from the example above:

```nix
let
  o = (inputs.codegen.lib.mkCodegen pkgs).openapi;

  api = o.spec { name = "todo"; src = ./api; }; # ./api/openapi.yaml plus the files it references

  generated = o.generate {
    spec = api;
    generators = [
      (o.plugins.oapiCodegen { package = "api"; out = "server/api"; generate = { models = true; stdHttpServer = true; strictServer = true; }; })
      (o.plugins.openapiTypescript { out = "web/src/api"; })
      (o.plugins.openapiGenerator { generator = "kotlin"; out = "android/api"; additionalProperties.packageName = "com.example.api"; })
    ];
  };
in {
  apps.aarch64-darwin.generate = { type = "app"; program = pkgs.lib.getExe (o.syncApp { inherit generated; }); };
  checks.aarch64-darwin = {
    validate = o.validate api;
    lint = o.lint { spec = api; ruleset = { extends = [ [ "spectral:oas" "recommended" ] ]; rules.operation-tags = "off"; }; };
    breaking = o.breaking { spec = api; against = o.spec { name = "todo"; src = "${inputs.main}/api"; }; };
    generated = o.checkGenerated { inherit generated; src = inputs.self; };
  };
}
```

[`examples/openapi`](../examples/openapi) is a complete, standalone example flake: a Go server from `oapiCodegen`, plus TypeScript (`openapiTypescript`), Python (`pythonClient`), and Rust (`openapiGenerator`) clients, with a check that runs every client against the server.

| Function                                                            | Tool                                                                                | Does                                                                                          |
| ------------------------------------------------------------------- | ----------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------- |
| `spec { name; src; entry ? "openapi.yaml"; }`                       |                                                                                     | A spec file, or a directory with an entry file                                                |
| `bundle { spec; composed ? true; format ? "yaml"; }`                | [vacuum](https://quobix.com/vacuum)                                                 | Joins a multi-file spec into one document                                                     |
| `validate spec`                                                     | openapi-generator ([swagger-parser](https://github.com/swagger-api/swagger-parser)) | Fails unless the spec is valid OpenAPI                                                        |
| `lint { spec; ruleset; failSeverity ? "error"; hardMode ? false; }` | vacuum                                                                              | Lints with a [Spectral](https://github.com/stoplightio/spectral)-style ruleset written in Nix |
| `breaking { spec; against; failOn ? "ERR"; }`                       | [oasdiff](https://github.com/oasdiff/oasdiff)                                       | Fails if `spec` breaks clients of `against`                                                   |
| `changelog { spec; against; format ? "markdown"; }`                 | oasdiff                                                                             | Writes the changes between two versions                                                       |
| `generate { spec; generators; }`                                    | see below                                                                           | Generates code from the composed bundle                                                       |

`generate` bundles the spec first, so every generator gets the same single document.
Composed mode turns each referenced file into a named component (`schemas/todo.yaml` becomes `#/components/schemas/todo`), so generated types get proper names.
Each generator runs in its own derivation.
`syncApp` and `checkGenerated` work as they do for [Buf](../buf/README.md).
Give each `out` a directory that holds only generated code, because [`syncApp` replaces it](../buf/README.md#what-syncapp-deletes).

`lint` defaults to vacuum's recommended rules.
A `ruleset` replaces them, so to adjust the recommended rules, extend them as in the example.
codegen.nix passes rule IDs and severities as you write them.

## Generators

| Preset                                                                                              | Tool                                                                                                      | Replaces                                                                          |
| --------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| `openapiGenerator { generator; additionalProperties; globalProperties; typeMappings; ignore; ... }` | openapi-generator, with 50+ generators (`openapi-generator-cli list`)                                     | its config file, `--global-property` and friends, and `.openapi-generator-ignore` |
| `oapiCodegen { package; generate; outputFile; outputOptions; compatibility; importMapping; }`       | oapi-codegen (Go types, clients, and servers)                                                             | `oapi-codegen.yaml`                                                               |
| `pythonClient { config; meta; }`                                                                    | openapi-python-client                                                                                     | its config file                                                                   |
| `openapiTypescript { outputFile ? "schema.d.ts"; args; }`                                           | [openapi-typescript](https://openapi-ts.dev) (for [openapi-fetch](https://openapi-ts.dev/openapi-fetch/)) | command-line flags                                                                |

Attribute names are camelCase, and codegen.nix converts them to the case each tool expects: kebab-case for oapi-codegen and snake_case for openapi-python-client.
Write openapi-generator's `additionalProperties` as the generator spells them.
A raw generator is `{ out; script; packages ? [ ]; }`, where `script` is a shell snippet that turns `"$spec"` (the bundled spec) into files under `"$dest"`.

openapi-generator also writes boilerplate (`git_push.sh`, `.travis.yml`, `docs/`, `test/`) that most projects don't commit.
Pass `ignore = [ "git_push.sh" ".travis.yml" "docs/**" "test/**" ];` to leave it out.

openapi-typescript isn't in Nixpkgs, so codegen.nix builds it, and the preset uses it automatically.
You can also use it directly from `pkgs.codegen.openapi.packages.openapi-typescript`.

## Development

This flake's tests are its checks, and the example has its own.
From the repository root:

```shell
nix flake check ./openapi
nix flake check ./examples/openapi
```
