# GraphQL tools that aren't in Nixpkgs. codegen.nix's presets use these
# alongside the tools Nixpkgs already has (graphql-client for Rust).
#
# The npm packages are pinned by package-lock.json files next to this one; to
# update one, change the versions in its package.json, run
# `npm install --package-lock-only` there, and update its `npmDepsHash`.
{ pkgs }:

let
  inherit (pkgs) lib;

  # An npm package of CLIs from `dir`'s package-lock.json, with `bins` wrapped
  # from their packages into $out/bin. NODE_PATH includes the package's
  # node_modules, because graphql-codegen resolves plugins from the working
  # directory.
  npmTools =
    {
      pname,
      version,
      dir,
      npmDepsHash,
      bins,
      meta,
    }:
    pkgs.buildNpmPackage {
      inherit
        pname
        version
        npmDepsHash
        meta
        ;
      src = dir;
      dontNpmBuild = true;
      nativeBuildInputs = [ pkgs.makeWrapper ];
      installPhase = ''
        runHook preInstall
        mkdir -p "$out/lib" "$out/bin"
        cp -R node_modules "$out/lib/node_modules"
        ${lib.concatStrings (
          lib.mapAttrsToList (name: path: ''
            makeWrapper ${lib.getExe pkgs.nodejs} "$out/bin/${name}" \
              --add-flags "$out/lib/node_modules/${path}" \
              --prefix NODE_PATH : "$out/lib/node_modules"
          '') bins
        )}
        runHook postInstall
      '';
    };
in
{
  # GraphQL Code Generator's CLI with its maintained plugins and presets
  # (typescript, typescript-operations, typescript-resolvers,
  # typed-document-node, client-preset, near-operation-file-preset,
  # schema-ast, introspection, and add).
  graphql-codegen = npmTools {
    pname = "graphql-codegen";
    version = "8.0.0";
    dir = ./graphql-codegen;
    npmDepsHash = "sha256-I7SAcv81ygVHEuuu2i2s+5k5O9ZMk/6yXsO79ts9YPs=";
    bins.graphql-codegen = "@graphql-codegen/cli/esm/bin.js";
    meta = {
      description = "Generate code from GraphQL schemas and operations";
      homepage = "https://the-guild.dev/graphql/codegen";
      license = lib.licenses.mit;
      mainProgram = "graphql-codegen";
    };
  };

  # GraphQL Inspector: schema diffs, breaking-change detection, and operation
  # validation.
  graphql-inspector = npmTools {
    pname = "graphql-inspector";
    version = "7.0.10";
    dir = ./graphql-inspector;
    npmDepsHash = "sha256-aX174iJ3yjUMxJBNMzUiQw306+pmLLUEM/y2QJgXtwM=";
    bins.graphql-inspector = "@graphql-inspector/cli/cjs/index.js";
    meta = {
      description = "Validate GraphQL schemas and operations and detect breaking changes";
      homepage = "https://the-guild.dev/graphql/inspector";
      license = lib.licenses.mit;
      mainProgram = "graphql-inspector";
    };
  };

  # Typed Go clients from GraphQL operations.
  # The last release, 0.8.1, doesn't build with current Go (its golang.org/x/tools
  # is too old), so this is a later commit.
  genqlient = pkgs.buildGoModule {
    pname = "genqlient";
    version = "0.8.1-unstable-2026-11-22";
    src = pkgs.fetchFromGitHub {
      owner = "Khan";
      repo = "genqlient";
      rev = "4899a9fdb7b3587b0530be62047aaa6f14c24bb4";
      hash = "sha256-XRdzS6HAel17wyYzBBTLvL3C+RhkiRl3yr0pqKY0rlM=";
    };
    vendorHash = "sha256-uAbiX8UUq+Rv73lTjBBUdj/GMjayaetyV7FI45ee214=";
    subPackages = [ "." ];
    doCheck = false;
    meta = {
      description = "Generate type-safe Go GraphQL clients";
      homepage = "https://github.com/Khan/genqlient";
      license = lib.licenses.mit;
      mainProgram = "genqlient";
    };
  };

  # Typed Python clients (pydantic models and an httpx client) from GraphQL
  # operations.
  ariadne-codegen = pkgs.python3Packages.buildPythonApplication rec {
    pname = "ariadne-codegen";
    version = "0.19.0";
    pyproject = true;
    src = pkgs.fetchPypi {
      pname = "ariadne_codegen";
      inherit version;
      hash = "sha256-UXAk4CtbuS6w0Tb+SQK1k6XKRbi6OKLGg+JGKQJJRxQ=";
    };
    build-system = [ pkgs.python3Packages.hatchling ];
    dependencies = [
      pkgs.python3Packages.click
      pkgs.python3Packages.graphql-core
      pkgs.python3Packages.httpx
      pkgs.python3Packages.pydantic
      pkgs.python3Packages.toml
    ];
    # It formats its output by running ruff, which Nixpkgs packages as a
    # program rather than a Python library.
    pythonRemoveDeps = [ "ruff" ];
    makeWrapperArgs = [
      "--prefix"
      "PATH"
      ":"
      (lib.makeBinPath [ pkgs.ruff ])
    ];
    pythonImportsCheck = [ "ariadne_codegen" ];
    meta = {
      description = "Generate fully typed Python GraphQL clients";
      homepage = "https://github.com/mirumee/ariadne-codegen";
      license = lib.licenses.bsd3;
      mainProgram = "ariadne-codegen";
    };
  };
}
