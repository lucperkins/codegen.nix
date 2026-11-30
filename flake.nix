{
  description = "codegen.nix: schema-driven code generation tools, configured with Nix";

  # Each tool is its own flake in a subdirectory (use e.g.
  # "github:lucperkins/codegen.nix?dir=buf" for just one). This flake combines
  # them all.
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
      helpers = import ./lib/flake.nix { inherit (inputs) nixpkgs flake-schemas; };
      inherit (helpers) forEachSupportedSystem;
      inherit (inputs.nixpkgs) lib;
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
      schemas = helpers.schemas ''
        The `lib` output provides codegen.nix's system-independent Nix functions.

        `lib.mkCodegen pkgs` (also available as `pkgs.codegen` via `overlays.default`) returns codegen.nix for a given Nixpkgs, with one attribute per tool:
        `buf` for Protobuf with buf, `capnp` for Cap'n Proto, `flatbuffers` for FlatBuffers, `graphql` for GraphQL, and `openapi` for OpenAPI. Each tool is also its own flake, in the subdirectory of the same name.
      '';

      # Usage: codegen = inputs.codegen.lib.mkCodegen pkgs;
      lib.mkCodegen = pkgs: lib.mergeAttrsList (eachTool (_: tool: tool.lib.mkCodegen pkgs));

      # Adds `pkgs.codegen`, with every tool.
      overlays.default = lib.composeManyExtensions (eachTool (_: tool: tool.overlays.default));

      packages = forEachSupportedSystem (
        { system, ... }: lib.mergeAttrsList (eachTool (_: tool: tool.packages.${system} or { }))
      );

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
          # Formatted with nixfmt (`nix fmt -- <files>` fixes them).
          nix-format =
            check "nix-format" pkgs.nixfmt
              "find . -name '*.nix' -print0 | xargs -0 nixfmt --check";
          # No unused bindings or arguments.
          deadnix = check "deadnix" pkgs.deadnix "deadnix --fail .";
          # No statix lint warnings.
          statix = check "statix" pkgs.statix "statix check .";
        }
      );

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt);
    };
}
