{
  lib,
  python3,
  stdenvNoCC,
  makeWrapper,
}:

let
  # What the code ariadne-codegen generates needs.
  python = python3.withPackages (ps: [
    ps.httpx
    ps.pydantic
  ]);
in
stdenvNoCC.mkDerivation {
  pname = "todos-client-python";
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
      --add-flags "$out/share/todos/main.py"
  '';
  meta = {
    description = "Client for the todo API in Python (ariadne-codegen)";
    mainProgram = "todos";
  };
}
