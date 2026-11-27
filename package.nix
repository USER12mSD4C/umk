{ lib, stdenv, wand2c }:

stdenv.mkDerivation {
  pname = "umk";
  version = "2.0.0";

  src = ./.;

  buildInputs = [ wand2c ];

  buildPhase = ''
    runHook preBuild
    wand2c umk.w -o umk
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 umk $out/bin/umk
    install -Dm644 umk.1 $out/share/man/man1/umk.1
    runHook postInstall
  '';

  meta = {
    description = "Simple build system with content hash caching";
    license = lib.licenses.mit;
    platforms = lib.platforms.unix;
    mainProgram = "umk";
  };
}
