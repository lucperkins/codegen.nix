{ lib, rustPlatform }:

rustPlatform.buildRustPackage {
  pname = "todos-rust";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./Cargo.toml
      ./Cargo.lock
      ./src
    ];
  };
  cargoLock.lockFile = ./Cargo.lock;
  meta = {
    description = "Writes and reads TodoList FlatBuffers in Rust";
    mainProgram = "todos";
  };
}
