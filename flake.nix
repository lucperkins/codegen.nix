{
  description = "codegen.nix: schema-driven code generation tools, configured with Nix";

  # Each tool is its own flake in a subdirectory, published to FlakeHub under its
  # own name (use e.g. "https://flakehub.com/f/lucperkins/codegen-buf/0.1"
  # for just one). This flake combines them all.
  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    flake-schemas.url = "https://flakehub.com/f/DeterminateSystems/flake-schemas/0";
    buf = {
      url = "path:./buf";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-schemas.follows = "flake-schemas";
    };
    capnp = {
      url = "path:./capnp";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-schemas.follows = "flake-schemas";
    };
    flatbuffers = {
      url = "path:./flatbuffers";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-schemas.follows = "flake-schemas";
    };
    graphql = {
      url = "path:./graphql";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-schemas.follows = "flake-schemas";
    };
    openapi = {
      url = "path:./openapi";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-schemas.follows = "flake-schemas";
    };
  };

  outputs =
    inputs:
    let
      inherit (inputs.nixpkgs) lib;
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forEachSupportedSystem =
        f:
        lib.genAttrs systems (
          system:
          f {
            inherit system;
            pkgs = import inputs.nixpkgs { inherit system; };
          }
        );
      tools = [
        "buf"
        "capnp"
        "flatbuffers"
        "graphql"
        "openapi"
      ];
      eachTool = f: map (name: f name inputs.${name}) tools;
    in
    {
      # Declaring `schemas` replaces Determinate Nix's defaults, so this includes
      # the default schemas for this flake's other outputs, plus one for `lib`.
      schemas = {
        inherit (inputs.flake-schemas.exportedSchemas)
          checks
          formatter
          overlays
          schemas
          ;
        lib = {
          version = 1;
          doc = ''
            The `lib` output provides codegen.nix's system-independent Nix functions.

            `lib.mkCodegen pkgs` (also available as `pkgs.codegen` via `overlays.default`) returns codegen.nix for a given Nixpkgs, with one attribute per tool:
            `buf` for Protobuf with buf, `capnp` for Cap'n Proto, `flatbuffers` for FlatBuffers, `graphql` for GraphQL, and `openapi` for OpenAPI. Each tool is also its own flake, in the subdirectory of the same name.
          '';
          inventory = output: {
            children = builtins.mapAttrs (name: value: {
              what = "library function";
              shortDescription =
                {
                  mkCodegen = "Instantiate codegen.nix for a Nixpkgs package set";
                }
                .${name} or "";
              evalChecks.isFunction = builtins.isFunction value;
            }) output;
          };
        };
      };

      # Usage: codegen = inputs.codegen.lib.mkCodegen pkgs;
      lib.mkCodegen = pkgs: lib.mergeAttrsList (eachTool (_: tool: tool.lib.mkCodegen pkgs));

      # Adds `pkgs.codegen`, with every tool.
      overlays.default = lib.composeManyExtensions (eachTool (_: tool: tool.overlays.default));

      # Repository-wide checks over every Nix file, including the tool flakes
      # and examples. Each tool's tests are in its own flake.
      checks = forEachSupportedSystem (
        { pkgs, ... }:
        let
          src = lib.fileset.toSource {
            root = ./.;
            fileset = lib.fileset.fileFilter (f: f.hasExt "nix") ./.;
          };
          check =
            name: tool: command:
            pkgs.runCommand name { nativeBuildInputs = [ tool ]; } ''
              cd ${src}
              ${command}
              touch "$out"
            '';
        in
        {
          # Formatted with nixfmt (`nix fmt` fixes them).
          nix-format =
            check "nix-format" pkgs.nixfmt
              "find . -name '*.nix' -print0 | xargs -0 nixfmt --check";
          # No unused bindings or arguments.
          deadnix = check "deadnix" pkgs.deadnix "deadnix --fail .";
          # No statix lint warnings.
          statix = check "statix" pkgs.statix "statix check .";
        }
      );

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt-tree);
    };
}
