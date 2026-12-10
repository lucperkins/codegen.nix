{ lib, buildGoModule }:

buildGoModule {
  pname = "todos-go";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./go.mod
      ./go.sum
      (lib.fileset.fileFilter (f: f.hasExt "go") ./.)
    ];
  };
  vendorHash = "sha256-Ukuc0XKy91B8Sl1sHm/RULpb/RKdoIJyi2jdAmqBG3A=";
  env.CGO_ENABLED = 0;
  meta = {
    description = "Writes and reads TodoList FlatBuffers in Go";
    mainProgram = "todos";
  };
}
