import Base

# ============================================================================
# Directions (doubled-width pointy-top hex grid)
# ============================================================================

type Direction is Data:
  DirE{}
  DirNE{}
  DirNW{}
  DirW{}
  DirSW{}
  DirSE{}

def directionText(d: Direction) -> String:
  match d:
    case DirE{}:
      "E"
    case DirNE{}:
      "NE"
    case DirNW{}:
      "NW"
    case DirW{}:
      "W"
    case DirSW{}:
      "SW"
    case DirSE{}:
      "SE"

def opposite(d: Direction) -> Direction:
  match d:
    case DirE{}:
      DirW{}
    case DirNE{}:
      DirSW{}
    case DirNW{}:
      DirSE{}
    case DirW{}:
      DirE{}
    case DirSW{}:
      DirNE{}
    case DirSE{}:
      DirNW{}

# ============================================================================
# Signed Integers (canonical: Pos{n} = +n, Neg{n} = -(n+1))
# ============================================================================

type Int is Data:
  Pos{n: Nat}
  Neg{n: Nat}

def intInc(x: Int) -> Int:
  match x:
    case Pos{n}:
      Pos{1n+n}
    case Neg{0n}:
      Pos{0n}
    case Neg{1n+p}:
      Neg{p}

def intDec(x: Int) -> Int:
  match x:
    case Pos{0n}:
      Neg{0n}
    case Pos{1n+p}:
      Pos{p}
    case Neg{n}:
      Neg{1n+n}

def intAdd2(x: Int) -> Int:
  intInc(intInc(x))

def intSub2(x: Int) -> Int:
  intDec(intDec(x))

def natAbsDiff(a: Nat, b: Nat) -> Nat:
  match a b:
    case 0n y:
      y
    case 1n+x 0n:
      1n+x
    case 1n+x 1n+y:
      natAbsDiff(x, y)

def intAbsDiff(a: Int, b: Int) -> Nat:
  match a b:
    case Pos{x} Pos{y}:
      natAbsDiff(x, y)
    case Neg{x} Neg{y}:
      natAbsDiff(x, y)
    case Pos{x} Neg{y}:
      Nat.add(x, 1n+y)
    case Neg{x} Pos{y}:
      Nat.add(1n+x, y)

def intShow(x: Int) -> String:
  match x:
    case Pos{n}:
      U32.show(U32.from_nat(n))
    case Neg{n}:
      "-" ++ U32.show(U32.from_nat(1n+n))

def intNegFromNat(n: Nat) -> Int:
  match n:
    case 0n:
      Pos{0n}
    case 1n+p:
      Neg{p}

def intParseNeg(m: Maybe<&2, U32>) -> Maybe<&2, Int>:
  match m:
    case None{}:
      None{}
    case Some{u}:
      Some{intNegFromNat(U32.to_nat(u))}

def intParsePos(m: Maybe<&2, U32>) -> Maybe<&2, Int>:
  match m:
    case None{}:
      None{}
    case Some{u}:
      Some{Pos{U32.to_nat(u)}}

def intParseHead(isMinus: Bool, c: Char, rest: String) -> Maybe<&2, Int>:
  match isMinus:
    case True{}:
      intParseNeg(U32.read(rest))
    case False{}:
      intParsePos(U32.read(SCon{c, rest}))

def intParse(s: String) -> Maybe<&2, Int>:
  match s:
    case SNil{}:
      None{}
    case SCon{+c, rest}:
      intParseHead(Char.is_eq(c, '-'), c, rest)

# ============================================================================
# Doubled-Width Hex Coordinates
# ============================================================================

type Coords is Data:
  Coords{row: Int, col: Int}

def step(c: Coords, d: Direction) -> Coords:
  match c:
    case Coords{r, q}:
      match d:
        case DirE{}:
          Coords{r, intAdd2(q)}
        case DirNE{}:
          Coords{intDec(r), intInc(q)}
        case DirNW{}:
          Coords{intDec(r), intDec(q)}
        case DirW{}:
          Coords{r, intSub2(q)}
        case DirSW{}:
          Coords{intInc(r), intDec(q)}
        case DirSE{}:
          Coords{intInc(r), intInc(q)}

def natDiv2(n: Nat) -> Nat:
  match n:
    case 0n:
      0n
    case 1n:
      0n
    case 2n+p:
      1n+natDiv2(p)

def hexDistance(a: Coords, b: Coords) -> Nat:
  match a b:
    case Coords{ar, ac} Coords{br, bc}:
      +drow : Nat = intAbsDiff(ar, br)
      +dcol : Nat = intAbsDiff(ac, bc)
      Nat.add(drow, natDiv2(Nat.sub(dcol, drow)))

def coordsShow(c: Coords) -> String:
  match c:
    case Coords{r, q}:
      intShow(r) ++ "," ++ intShow(q)

def intToKeyU32(x: Int) -> U32:
  match x:
    case Pos{n}:
      U32.add(128, U32.from_nat(n))
    case Neg{n}:
      U32.sub(127, U32.from_nat(n))

def coordsKey(c: Coords) -> String:
  match c:
    case Coords{r, q}:
      SCon{Chr{intToKeyU32(r)}, SCon{Chr{intToKeyU32(q)}, SNil{}}}

def coordsFromPair(mr: Maybe<&2, Int>, mc: Maybe<&2, Int>) -> Maybe<&2, Coords>:
  match mr:
    case None{}:
      None{}
    case Some{r}:
      match mc:
        case None{}:
          None{}
        case Some{q}:
          Some{Coords{r, q}}

def coordsFromParts(parts: List<&2, String>) -> Maybe<&2, Coords>:
  match parts:
    case Con{rs, Con{cs, Nil{}}}:
      coordsFromPair(intParse(rs), intParse(cs))
    case _:
      None{}

def coordsParse(s: String) -> Maybe<&2, Coords>:
  coordsFromParts(String.split(s, ','))

# ============================================================================
# Orders
# ============================================================================

type Order is Data:
  Order{kind: String, coords: String, hasDir: Bool, direction: Direction}

def isValidOrder(o: Order) -> Bool:
  match o:
    case Order{+kind, coords, +hasDir, dir}:
      isMove : Bool = Bool.and(String.eq(kind, "MOVE"), hasDir)
      isAttack : Bool = Bool.and(String.eq(kind, "ATTACK"), hasDir)
      isSpawn : Bool = Bool.and(String.eq(kind, "SPAWN"), hasDir)
      isWall : Bool = Bool.and(String.eq(kind, "BUILD_WALL"), hasDir)
      isForage : Bool = String.eq(kind, "FORAGE")
      isHive : Bool = String.eq(kind, "BUILD_HIVE")
      isStay : Bool = String.eq(kind, "STAY")
      Bool.or(isMove,
        Bool.or(isAttack,
          Bool.or(isSpawn,
            Bool.or(isWall,
              Bool.or(isForage,
                Bool.or(isHive, isStay))))))

def maxOrdersFor(numBees: Nat, numHives: Nat) -> Nat:
  Nat.add(Nat.mul(2n, Nat.add(numBees, numHives)), 16n)

def takeOrders(n: Nat, xs: List<&2, Order>) -> List<&2, Order>:
  match n xs:
    case 0n _:
      Nil{}
    case 1n+p Nil{}:
      Nil{}
    case 1n+p Con{h, t}:
      Con{h, takeOrders(p, t)}

# ============================================================================
# Board State & Action Masking
# ============================================================================

type Terrain is Data:
  TerrainEmpty{}
  TerrainRock{}
  TerrainField{}

type EntityKind is Data:
  EntNone{}
  EntWall{}
  EntHive{}
  EntBee{}

type HexCell is Data:
  HexCell{
    coords: Coords,
    coordStr: String,
    terrain: Terrain,
    flowers: U32,
    entKind: EntityKind,
    entPlayer: U32,
    hasFlower: Bool
  }

type BeeInfo is Data:
  BeeInfo{coords: Coords, coordStr: String, hasFlower: Bool}

type HiveInfo is Data:
  HiveInfo{coords: Coords, coordStr: String}

type FullGameState is Data:
  FullGameState{
    turn: U32,
    maxTurns: U32,
    beeCost: U32,
    hiveCost: U32,
    wallCost: U32,
    numPlayers: U32,
    myPlayer: U32,
    myResources: U32,
    hexMap: Map<&2, Maybe<&2, HexCell>>,
    cells: List<&2, HexCell>,
    myBees: List<&2, BeeInfo>,
    myHives: List<&2, HiveInfo>
  }

def emptyHexMap() -> Map<&2, Maybe<&2, HexCell>>:
  Map.new(&2, Maybe<&2, HexCell>)

def setHexCell(m: Map<&2, Maybe<&2, HexCell>>, key: String, cell: HexCell) -> Map<&2, Maybe<&2, HexCell>>:
  Map.set(&2, Maybe<&2, HexCell>, m, key, Some{cell})

def lookupCellUnwrap(pair: Map<&2, Maybe<&2, HexCell>> & Maybe<&2, HexCell>) -> Maybe<&2, HexCell>:
  (m2, val) = pair
  val

def lookupCell(m: Map<&2, Maybe<&2, HexCell>>, key: String) -> Maybe<&2, HexCell>:
  lookupCellUnwrap(Map.get(Maybe<&2, HexCell>, None{}, m, key))

def isTerrainWalkable(t: Terrain) -> Bool:
  match t:
    case TerrainEmpty{}:
      True{}
    case TerrainField{}:
      True{}
    case TerrainRock{}:
      False{}

def cellHasFlowers(cell: Maybe<&2, HexCell>) -> Bool:
  match cell:
    case None{}:
      False{}
    case Some{HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      match terrain:
        case TerrainField{}:
          U32.is_gt(flowers, 0)
        case _:
          False{}
