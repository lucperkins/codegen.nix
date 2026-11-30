# protoc plugins that aren't in Nixpkgs, pinned and built from source or
# published artifacts. codegen.nix's plugin presets use these alongside the plugins
# Nixpkgs already has.
{ pkgs }:

let
  inherit (pkgs) lib;

  # Pure-Python plugins published as wheels on PyPI.
  pythonPlugin =
    {
      pname,
      version,
      hash,
      dependencies,
      description,
      homepage,
    }:
    pkgs.python3Packages.buildPythonApplication {
      inherit pname version;
      format = "wheel";
      src = pkgs.python3Packages.fetchPypi {
        inherit version hash;
        pname = lib.replaceStrings [ "-" ] [ "_" ] pname;
        format = "wheel";
        dist = "py3";
        python = "py3";
      };
      inherit dependencies;
      meta = {
        inherit description homepage;
        license = lib.licenses.asl20;
        mainProgram = pname;
      };
    };
in
{
  # Rust messages (buffa) plus protoc-gen-buffa-packaging, which assembles
  # generated files into a mod.rs tree.
  protoc-gen-buffa = pkgs.callPackage ./buffa.nix { };

  # Rust Connect service stubs, on top of buffa.
  protoc-gen-connect-rust = pkgs.rustPlatform.buildRustPackage rec {
    pname = "connectrpc-codegen";
    version = "0.9.0";
    src = pkgs.fetchCrate {
      inherit pname version;
      hash = "sha256-f9MW/JbPW5bbHcJ3l5J3YFiFQdnkg3N8NTpiWH8d7LU=";
    };
    cargoHash = "sha256-eyWjHSUF0ZPtU/nrRXGQSmkhLOA+yHDDKfmfeu51ZMQ=";
    doCheck = false;
    meta = {
      description = "protoc plugin generating ConnectRPC Rust service bindings";
      homepage = "https://github.com/connectrpc/connect-rust";
      license = lib.licenses.asl20;
      mainProgram = "protoc-gen-connect-rust";
    };
  };

  # Python messages for protobuf-py, the runtime connect-python builds on.
  protoc-gen-py = pythonPlugin {
    pname = "protoc-gen-py";
    version = "0.7.0";
    hash = "sha256-N9ZRvXDUOExzgYqgbMZJZAbv84EbMfDvppeHrX8fPS4=";
    dependencies = [ pkgs.python3Packages.protobuf-py ];
    description = "protoc plugin generating protobuf-py Python code";
    homepage = "https://protobufpy.com";
  };

  # Python Connect service stubs.
  protoc-gen-connectrpc = pythonPlugin {
    pname = "protoc-gen-connectrpc";
    version = "0.13.0";
    hash = "sha256-oSJKJfxNc+eRDLKbnXbIrPQrkitF5/dL/QafGhX1VVg=";
    dependencies = [ pkgs.python3Packages.protobuf-py ];
    description = "protoc plugin generating connect-python service stubs";
    homepage = "https://github.com/connectrpc/connect-python";
  };
}
