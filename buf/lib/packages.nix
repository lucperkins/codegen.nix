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
  protoc-gen-buffa = pkgs.rustPlatform.buildRustPackage rec {
    pname = "protoc-gen-buffa";
    version = "0.9.2";
    src = pkgs.fetchFromGitHub {
      owner = "anthropics";
      repo = "buffa";
      tag = "v${version}";
      hash = "sha256-D0PWwALMdZ9NeAdfvOmiygrRQRGUrb45JzbndPPLgW0=";
    };
    cargoHash = "sha256-V7Oh4z4MLPazA/KZlsxMEsOZbewyPsvbwJ6QVgsoz/0=";
    cargoBuildFlags = [
      "--package"
      "protoc-gen-buffa"
      "--package"
      "protoc-gen-buffa-packaging"
    ];
    # The workspace test suite needs protoc, buf, and network-free fixtures that
    # aren't worth wiring up here; codegen.nix's checks exercise the plugins
    # instead.
    doCheck = false;
    meta = {
      description = "protoc plugins for generating Rust code with buffa";
      homepage = "https://github.com/anthropics/buffa";
      license = lib.licenses.asl20;
      mainProgram = "protoc-gen-buffa";
    };
  };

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
