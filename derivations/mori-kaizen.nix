{ inputs, system }:
let
  inherit (inputs) mori-kaizen-src mori-kaizen-mori-src mori-kaizen-app-src;
  pkgs = import mori-kaizen-src.inputs.nixpkgs { inherit system; };
  hl = pkgs.haskell.lib.compose;
  haskellNix = mori-kaizen-src.inputs.haskell-nix;
  cohort = "rei-keiro-0.26";
  runtimeSelection = builtins.fromJSON (builtins.readFile "${haskellNix}/cabal/profiles/${cohort}/selection.json");
  applicationCohort = import "${haskellNix}/generated/profiles/${cohort}/cohort-versions.nix";
  runtime = haskellNix.lib.mkRuntimePackageSet (runtimeSelection // { inherit applicationCohort; });

  application = final: _prev:
    let
      configure = drv: hl.dontHaddock (hl.disableLibraryProfiling (hl.dontCheck drv));
      sibling = name: src: configure (hl.overrideCabal (_: {
        inherit src;
        sourceRoot = "source/${name}";
      }) (final.callCabal2nix name (src + "/${name}") { }));
      # Released versions from mori://shinzui/mori-kaizen/packages/mori-kaizen
      # that postdate the shared cohort.
      newerPackages = {
        claude-hs = [ "0.1.0.0" "sha256-/yIoQaO2pm3A1f9l3LV5KbpwXeywjkV0lhWZ+IhrLis=" ];
        openai = [ "2.5.4" "sha256-DN++TyDWVP3AU8QGzan+g4eTIioYZGjGLFuvi1Z4mZA=" ];
        baikai = [ "0.11.0.0" "sha256-J2kvrOjuF97OIB+Fvj8gjIXHH1/GyiwULmw6QKVJiqc=" ];
        baikai-claude = [ "0.7.3.1" "sha256-FEgfTaIabrjRuLYn5bsn3yRxeKbIknybM52/JRvXn2w=" ];
        baikai-effectful = [ "0.5.0.1" "sha256-YePLnouIVrUjwUy2XVqJaUTMNaX4Hx0CZhwTMitbceE=" ];
        baikai-openai = [ "0.7.4.0" "sha256-ZOVv6ryNCPt7NwI2BEZB6coQ8pklg2wU3FV+FA7I/b4=" ];
        kioku-api = [ "0.15.0.0" "sha256-d5Osg7O3CqTLYWTKJLLbW/spL6mDvTrtiMyXq2zGyNw=" ];
        kioku-core = [ "0.15.0.0" "sha256-zX4LOpJxzXdjgQg4MzMKA7CtegZKqzbXf/7Fia0CluM=" ];
        kioku-migrations = [ "0.15.0.0" "sha256-Cm9g8IIk93Ya0zSMXgD0gE/8/jsdXTN9Ucjy8QR9kZY=" ];
        okf-core = [ "0.14.0.0" "sha256-xCtWIMuGsa0AcupERzCs5j9JMTnf0JzNKtL9+vLtLKo=" ];
        shikumi = [ "0.5.1.1" "sha256-0S4sFgwyxVahqp+H1Qb/TlSBFvJ9uhjdka5N2EOQJ1g=" ];
        shikumi-cache = [ "0.2.1.2" "sha256-ksShnHYOlYUeA0Fd5PU042zrlh+Mi7tmsuHU/YSFIY4=" ];
        shikumi-compile = [ "0.2.2.1" "sha256-ORhflPVGGvaraLH0viIXSHH/7Lqx/DyrbNtn6+mdodc=" ];
        shikumi-eval = [ "0.3.1.1" "sha256-z0fYKq3g0pUfhmVjRvQUwqu1CEdzOiNc2UBtebFfjjE=" ];
        shikumi-optimize = [ "0.4.0.0" "sha256-BuSyq7qZwFcB4X3LMqxh5dHmSNyLq4lc7aOGr8yjK9s=" ];
        shikumi-trace = [ "0.3.2.1" "sha256-fh27oeFViBet20/mFBvd2wHQlVNv1KdITvySEFLrl3I=" ];
      };
    in
    pkgs.lib.mapAttrs (pkg: spec: configure (final.callHackageDirect {
      inherit pkg;
      ver = builtins.elemAt spec 0;
      sha256 = builtins.elemAt spec 1;
    } { })) newerPackages // {
      # The receiver only accepts deliveries from the local Mori runtime.
      mori-app = hl.overrideCabal (_: {
        postPatch = ''
          substituteInPlace src/MoriApp/Server.hs --replace-fail \
            'Warp.run p (app spec env)' \
            'Warp.runSettings (Warp.setHost "127.0.0.1" (Warp.setPort p Warp.defaultSettings)) (app spec env)'
        '';
      }) (sibling "mori-app" mori-kaizen-app-src);
      mori-client = sibling "mori-client" mori-kaizen-mori-src;
      mori-types = sibling "mori-types" mori-kaizen-mori-src;
      mori-kaizen = configure (final.callCabal2nix "mori-kaizen" mori-kaizen-src { });
    };
in
(runtime.mkApplicationScope pkgs application).mori-kaizen
