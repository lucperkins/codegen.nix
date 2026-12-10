{
  lib,
  python3,
  stdenvNoCC,
  makeWrapper,
}:

let
  python = python3.withPackages (ps: [
    ps.connectrpc
    ps.protobuf-py
    ps.uvicorn
  ]);
in
stdenvNoCC.mkDerivation {
  pname = "todos-python";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.fileFilter (f: f.hasExt "py") ./.;
  };
  nativeBuildInputs = [ makeWrapper ];
  installPhase = ''
    mkdir -p "$out/share/todos" "$out/bin"
    cp -r . "$out/share/todos"
    makeWrapper ${lib.getExe python} "$out/bin/todos" \
      --add-flags "$out/share/todos/server.py"
  '';
  meta = {
    description = "TodoService backend in Python (connect-python)";
    mainProgram = "todos";
  };
}
