# Plugin presets for `generate`. A plugin spec is a Smithy build plugin and its
# settings, which would otherwise be an entry under `plugins` in
# smithy-build.json:
#
#   { out = "gen/foo"; plugin = "foo-codegen"; settings = { ... }; deps = [ (maven { lockFile = ./smithy-lock.json; }) ]; }
#
# Each preset brings its generator's jars, pinned by the files in ./locks.
# Every preset takes `settings`, for the generator's settings that don't have
# their own argument; names and values are passed as written. Every preset but
# `openapi` also takes `path`, a subdirectory of the plugin's output to use in
# place of all of it.
{
  pkgs,
  lib,
  libraries,
}:

let
  rust =
    kind:
    {
      service,
      out,
      module,
      moduleVersion ? "0.1.0",
      moduleAuthors ? [ "codegen.nix" ],
      path ? ".",
      settings ? { },
    }:
    {
      inherit out path;
      plugin = "rust-${kind}-codegen";
      deps = [ libraries.rust ];
      # The generator formats its output with `cargo fmt`.
      packages = [
        pkgs.cargo
        pkgs.rustfmt
      ];
      settings = {
        inherit
          service
          module
          moduleVersion
          moduleAuthors
          ;
        # The runtime crates that match the generator, from crates.io.
        runtimeConfig.version = "DEFAULT";
      }
      // settings;
    };

  typescript =
    plugin:
    {
      service,
      out,
      package,
      packageVersion ? "0.1.0",
      path ? ".",
      settings ? { },
    }:
    {
      inherit out path plugin;
      deps = [ libraries.typescript ];
      settings = {
        inherit service package packageVersion;
      }
      // settings;
    };
in
{
  # An OpenAPI spec, as <Service>.openapi.json.
  #
  #   service   Shape ID of the service, e.g. "acme.todo#Todos".
  #   protocol  Shape ID of the protocol trait to convert, for services that
  #             have more than one, e.g. "aws.protocols#restJson1".
  #   version   OpenAPI version: "3.0.2" or "3.1.0".
  openapi =
    {
      service,
      out,
      protocol ? null,
      version ? "3.1.0",
      settings ? { },
    }:
    {
      inherit out;
      plugin = "openapi";
      deps = [ libraries.openapi ];
      settings = {
        inherit service version;
      }
      // lib.optionalAttrs (protocol != null) { inherit protocol; }
      // settings;
    };

  # A TypeScript client package. Its code imports ../package.json, so keep the
  # whole package instead of setting `path`.
  #
  #   package  npm package name.
  typescriptClient = typescript "typescript-client-codegen";

  # A TypeScript server package, to implement handlers for. Takes the same
  # arguments as `typescriptClient`.
  typescriptServer = typescript "typescript-ssdk-codegen";

  # A Rust client crate.
  #
  #   module  Crate name.
  rustClient = rust "client";

  # A Rust server crate, which routes requests to handlers as a Tower service.
  # Takes the same arguments as `rustClient`.
  rustServer = rust "server";

  # Java, with smithy-java.
  #
  #   namespace  Java package for the generated classes.
  #   modes      What to generate: any of "client", "server", and "types".
  java =
    {
      service,
      out,
      namespace,
      modes ? [ "client" ],
      path ? ".",
      settings ? { },
    }:
    {
      inherit out path;
      plugin = "java-codegen";
      deps = [ libraries.java ];
      settings = {
        inherit service namespace modes;
      }
      // settings;
    };
}
