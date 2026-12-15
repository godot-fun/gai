extends "GenesisParts.gd"

## Dispatch once per frame. Only the active model builds poses, even
## while previous turns are still being drawn into the history texture.
const M := GeometricGenesis.Sculpture
const Minerals := preload("GenesisMinerals.gd")
const Kinetics := preload("GenesisKinetics.gd")
const Celestial := preload("GenesisCelestial.gd")
const Life := preload("GenesisLife.gd")
const Architecture := preload("GenesisArchitecture.gd")
const Nature := preload("GenesisNature.gd")
const Polyhedra := preload("GenesisPolyhedra.gd")
const Machines := preload("GenesisMachines.gd")
const Motion := preload("GenesisMotion.gd")
const Curves3D := preload("GenesisCurves3D.gd")
const Landscapes := preload("GenesisLandscapes.gd")
const Artifacts := preload("GenesisArtifacts.gd")
const Structures := preload("GenesisStructures.gd")
const Constellations := preload("GenesisConstellations.gd")
const Garden := preload("GenesisGarden.gd")
const Finale := preload("GenesisFinale.gd")


func compose(spec: Vector4, time: float, growth: float, release: float) -> void:
	begin(spec, time, growth, release)
	match int(spec.x):
		M.QUARTZ:
			Minerals.quartz(self)
		M.CUBES:
			Minerals.cubes(self)
		M.ASTER:
			Minerals.aster(self)
		M.LOTUS:
			Minerals.lotus(self)
		M.HELIX:
			Kinetics.helix(self)
		M.ESCAPEMENT:
			Kinetics.escapement(self)
		M.MONARCH:
			Kinetics.monarch(self)
		M.TIDE:
			Kinetics.tide(self)
		M.SATURN:
			Celestial.saturn(self)
		M.FROST:
			Celestial.frost(self)
		M.SPOOL:
			Celestial.spool(self)
		M.NAUTILUS:
			Celestial.nautilus(self)
		M.ICOSAHEDRON:
			Life.icosahedron(self)
		M.CRANE:
			Life.crane(self)
		M.CAUSEWAY:
			Life.causeway(self)
		M.MEDUSA:
			Life.medusa(self)
		M.CYPRESS:
			Architecture.cypress(self)
		M.STAIRS:
			Architecture.stairs(self)
		M.WINDOW:
			Architecture.window(self)
		M.ORRERY:
			Architecture.orrery(self)
		M.MANTA:
			Nature.manta(self)
		M.PAGODA:
			Nature.pagoda(self)
		M.FLOCK:
			Nature.flock(self)
		M.SOLSTICE:
			Nature.solstice(self)
		M.DIAMOND:
			Polyhedra.diamond(self)
		M.HYPERCUBE:
			Polyhedra.hypercube(self)
		M.FOLDING_FAN:
			Polyhedra.folding_fan(self)
		M.GALAXY:
			Polyhedra.galaxy(self)
		M.LYRE:
			Machines.lyre(self)
		M.PINECONE:
			Machines.pinecone(self)
		M.SAIL:
			Machines.sail(self)
		M.CROWN:
			Machines.crown(self)
		M.SIERPINSKI:
			Motion.sierpinski(self)
		M.PENDULUM:
			Motion.pendulum(self)
		M.DRAGONFLY:
			Motion.dragonfly(self)
		M.FOUNTAIN:
			Motion.fountain(self)
		M.ARCADE:
			Curves3D.arcade(self)
		M.ENNEPER:
			Curves3D.enneper(self)
		M.LANTERN:
			Curves3D.lantern(self)
		M.BINARY:
			Curves3D.binary(self)
		M.SUMMITS:
			Landscapes.summits(self)
		M.DANDELION:
			Landscapes.dandelion(self)
		M.KITE:
			Landscapes.kite(self)
		M.BOOK:
			Landscapes.book(self)
		M.VESSEL:
			Artifacts.vessel(self)
		M.COMPASS_ROSE:
			Artifacts.compass_rose(self)
		M.KOI:
			Artifacts.koi(self)
		M.IRIS:
			Artifacts.iris(self)
		M.PLUME:
			Structures.plume(self)
		M.BRIDGE:
			Structures.bridge(self)
		M.COMET:
			Structures.comet(self)
		M.MAZE:
			Structures.maze(self)
		M.BLOSSOM:
			Constellations.blossom(self)
		M.AURORA:
			Constellations.aurora(self)
		M.PHASES:
			Constellations.phases(self)
		M.DODECAHEDRON:
			Constellations.dodecahedron(self)
		M.CHIMES:
			Garden.chimes(self)
		M.SUNFLOWER:
			Garden.sunflower(self)
		M.PEACOCK:
			Garden.peacock(self)
		M.MOBILE:
			Garden.mobile(self)
		M.FLAME:
			Finale.flame(self)
		M.PINWHEEL:
			Finale.pinwheel(self)
		M.TUNNEL:
			Finale.tunnel(self)
		M.SUPERNOVA:
			Finale.supernova(self)
	assert(count == int(spec.y))
	pass
