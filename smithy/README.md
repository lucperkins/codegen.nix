# <img src="https://github.com/smithy-lang.png?size=80" width="40" height="40" alt="" align="texttop"> Smithy

Part of [codegen.nix](../README.md).
You can find this flake on FlakeHub at [`lucperkins/codegen-smithy`](https://flakehub.com/flake/lucperkins/codegen-smithy).

```nix
{
  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    codegen.url = "https://flakehub.com/f/lucperkins/codegen-smithy/0.1";
  };

  outputs = inputs: {
    # Your outputs here
  };
}
```

codegen.nix runs the [Smithy](https://smithy.io) CLI as derivations and writes `smithy-build.json` from Nix.
Nix fetches the Maven packages that hold Smithy's traits, linters, and code generators, so builds don't need the network.

## Usage

With the `codegen` input from the example above:

```nix
let
  s = (inputs.codegen.lib.mkCodegen pkgs).smithy;

  api = s.model {
    name = "todo";
    src = ./model;
    deps = [ s.libraries.traits ]; # aws.protocols, smithy.framework, and so on
  };

  service = "acme.todo#Todos";

  generated = s.generate {
    model = api;
    plugins = [
      (s.plugins.rustServer { inherit service; out = "server/sdk"; module = "todo-server-sdk"; })
      (s.plugins.typescriptClient { inherit service; out = "web/todo-client"; package = "@acme/todos"; })
      (s.plugins.openapi { inherit service; out = "openapi"; })
    ];
  };
in {
  apps.aarch64-darwin.generate = { type = "app"; program = pkgs.lib.getExe (s.syncApp { inherit generated; }); };
  checks.aarch64-darwin = {
    validate = s.validate api;
    format = s.format api;
    lint = s.lint { model = api; validators = [ { name = "CamelCase"; } ]; };
    breaking = s.breaking { model = api; against = s.model { name = "todo"; src = "${inputs.main}/model"; deps = [ s.libraries.traits ]; }; };
    generated = s.checkGenerated { inherit generated; src = inputs.self; };
  };
}
```

[`examples/smithy`](../examples/smithy) is a complete, standalone example flake: a Rust server, Rust and TypeScript clients, and an OpenAPI spec, with a check that runs every client against the server.

| Function                                                                                             | Smithy command          | Does                                                                                        |
| ---------------------------------------------------------------------------------------------------- | ----------------------- | ------------------------------------------------------------------------------------------- |
| `model { name; src; deps ? [ ]; }`                                                                   |                         | A directory of `.smithy` or JSON AST files, plus the models and libraries it uses           |
| `validate model`                                                                                     | `smithy validate`       | Fails unless the model is valid                                                             |
| `lint { model; validators; suppressions; severityOverrides; failSeverity ? "WARNING"; deps ? [ ]; }` | `smithy validate`       | Validates with [linters](https://smithy.io/2.0/guides/model-linters.html) configured in Nix |
| `format model`                                                                                       | `smithy format --check` | Fails if any file isn't formatted                                                           |
| `breaking { model; against; failSeverity ? "DANGER"; }`                                              | `smithy diff`           | Fails if `model` breaks users of `against`                                                  |
| `ast model`                                                                                          | `smithy ast`            | Writes the model as one JSON document                                                       |
| `generate { model; plugins; transforms ? [ ]; }`                                                     | `smithy build`          | Generates code                                                                              |
| `maven { lockFile; }`                                                                                |                         | A library from the Maven packages in a `smithy-lock.json`                                   |
| `lockApp { dependencies; file ? "smithy-lock.json"; repositories ? [ ]; }`                           | `smithy lock`           | A program that writes that file                                                             |

Each plugin runs in its own derivation with its own class path, so generators built for different versions of Smithy don't conflict.
`transforms` are the [transforms](https://smithy.io/2.0/guides/smithy-build-json.html#transforms) of a `smithy-build.json` projection, written as Nix.
`syncApp` and `checkGenerated` work as they do for [Buf](../buf/README.md).
Give each `out` a directory that holds only generated code, because [`syncApp` replaces it](../buf/README.md#what-syncapp-deletes).

## Plugins

| Preset                                                          | Tool                                                                                         | Generates                       |
| --------------------------------------------------------------- | -------------------------------------------------------------------------------------------- | ------------------------------- |
| `openapi { service; protocol; version ? "3.1.0"; }`             | [smithy-openapi](https://smithy.io/2.0/guides/model-translations/converting-to-openapi.html) | An OpenAPI spec                 |
| `typescriptClient { service; package; packageVersion; }`        | [smithy-typescript](https://github.com/smithy-lang/smithy-typescript)                        | A client package                |
| `typescriptServer { service; package; packageVersion; }`        | smithy-typescript                                                                            | A server package                |
| `rustClient { service; module; moduleVersion; moduleAuthors; }` | [smithy-rs](https://github.com/smithy-lang/smithy-rs)                                        | A client crate                  |
| `rustServer { service; module; moduleVersion; moduleAuthors; }` | smithy-rs                                                                                    | A server crate                  |
| `java { service; namespace; modes ? [ "client" ]; }`            | [smithy-java](https://github.com/smithy-lang/smithy-java)                                    | Client, server, or type classes |

Every preset takes `out` and `settings`, which holds any of the generator's other settings, written as the generator spells them.
Every preset but `openapi` also takes `path`, a subdirectory of the generator's output to use in place of all of it.

There are no presets for Go and Kotlin, because the generators on Maven Central don't include any protocols, so the clients that they generate can't make requests.

## Maven packages

`libraries.traits` has the shapes in the `aws.*`, `smithy.protocols`, `smithy.framework`, and `smithy.waiters` namespaces.
For any other Maven package, such as a generator without a preset, write a lock file with `lockApp`:

```nix
apps.aarch64-darwin.lock = {
  type = "app";
  program = pkgs.lib.getExe (s.lockApp { dependencies = [ "com.example:foo-codegen:1.0.0" ]; });
};
```

Run it with `nix run .#lock`, commit `smithy-lock.json`, and use it in a raw plugin, or in the `deps` of a model:

```nix
{
  out = "gen/foo";
  plugin = "foo-codegen";
  settings.service = "acme.todo#Todos";
  deps = [ (s.maven { lockFile = ./smithy-lock.json; }) ];
}
```

When several libraries have the same package, the newest version wins.

## Development

This flake's tests are its checks, and the example has its own.
From the repository root:

```shell
nix flake check ./smithy
nix flake check ./examples/smithy
```
