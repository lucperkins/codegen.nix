{ lib, buildGoModule }:

buildGoModule {
  pname = "todos-client-go";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./go.mod
      ./go.sum
      (lib.fileset.fileFilter (f: f.hasExt "go") ./.)
    ];
  };
  vendorHash = "sha256-Ej4yxLvhQ3OQbzj3ghsgeZe7uI5whwxMhhUGqSA+qeA=";
  env.CGO_ENABLED = 0;
  meta = {
    description = "Client for the todo API in Go (genqlient)";
    mainProgram = "todos";
  };
}
