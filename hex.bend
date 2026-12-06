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

def directionOf(d: Nat) -> Direction:
  match d:
    case 0n:
      DirE{}
    case 1n:
      DirNE{}
    case 2n:
      DirNW{}
    case 3n:
      DirW{}
    case 4n:
      DirSW{}
    case 5n+p:
      DirSE{}

def directionToNat(d: Direction) -> Nat:
  match d:
    case DirE{}:
      0n
    case DirNE{}:
      1n
    case DirNW{}:
      2n
    case DirW{}:
      3n
    case DirSW{}:
      4n
    case DirSE{}:
      5n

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

def pickDirection(e: Bool, ne: Bool, nw: Bool, w: Bool, sw: Bool, se: Bool) -> Maybe<&2, Direction>:
  match e:
    case True{}:
      Some{DirE{}}
    case False{}:
      match ne:
        case True{}:
          Some{DirNE{}}
        case False{}:
          match nw:
            case True{}:
              Some{DirNW{}}
            case False{}:
              match w:
                case True{}:
                  Some{DirW{}}
                case False{}:
                  match sw:
                    case True{}:
                      Some{DirSW{}}
                    case False{}:
                      match se:
                        case True{}:
                          Some{DirSE{}}
                        case False{}:
                          None{}

def directionOfText(+t: String) -> Maybe<&2, Direction>:
  pickDirection(
    String.eq(t, "E"),
    String.eq(t, "NE"),
    String.eq(t, "NW"),
    String.eq(t, "W"),
    String.eq(t, "SW"),
    String.eq(t, "SE"))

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

def intZero() -> Int:
  Pos{0n}

def intFromNat(n: Nat) -> Int:
  Pos{n}

def intFromU32(u: U32) -> Int:
  Pos{U32.to_nat(u)}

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

# Signed difference (a - b) as (isNeg, absDiff)
def natCmpSub(a: Nat, b: Nat) -> Bool & Nat:
  match a b:
    case 0n 0n:
      (False{}, 0n)
    case 0n 1n+y:
      (True{}, 1n+y)
    case 1n+x 0n:
      (False{}, 1n+x)
    case 1n+x 1n+y:
      natCmpSub(x, y)

def intDiffSignMag(a: Int, b: Int) -> Bool & Nat:
  match a b:
    case Pos{x} Pos{y}:
      natCmpSub(x, y)
    case Neg{x} Neg{y}:
      natCmpSub(y, x)
    case Pos{x} Neg{y}:
      (False{}, Nat.add(x, 1n+y))
    case Neg{x} Pos{y}:
      (True{}, Nat.add(1n+x, y))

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

def intNeg(x: Int) -> Int:
  match x:
    case Pos{0n}:
      Pos{0n}
    case Pos{1n+p}:
      Neg{p}
    case Neg{n}:
      Pos{1n+n}

def intAbs(x: Int) -> Nat:
  match x:
    case Pos{n}:
      n
    case Neg{n}:
      1n+n

def intFromSignMag(isNeg: Bool, mag: Nat) -> Int:
  match isNeg:
    case True{}:
      intNegFromNat(mag)
    case False{}:
      Pos{mag}

def intFromSignMagPair(p: Bool & Nat) -> Int:
  (isNeg, mag) = p
  intFromSignMag(isNeg, mag)

def intSub(a: Int, b: Int) -> Int:
  intFromSignMagPair(intDiffSignMag(a, b))

def intAdd(a: Int, b: Int) -> Int:
  intSub(a, intNeg(b))

def intMul2(x: Int) -> Int:
  match x:
    case Pos{n}:
      Pos{Nat.mul(2n, n)}
    case Neg{n}:
      intNegFromNat(Nat.mul(2n, 1n+n))

def intDiv2(x: Int) -> Int:
  match x:
    case Pos{n}:
      Pos{natDiv2(n)}
    case Neg{n}:
      intNegFromNat(natDiv2(1n+n))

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
# Orders & Per-Bee Action Space (size 20)
# ============================================================================

type Order is Data:
  Order{kind: String, coords: String, hasDir: Bool, direction: Direction}

type Action is Data:
  ActMove{dir: Direction}
  ActAttack{dir: Direction}
  ActForage{}
  ActBuildWall{dir: Direction}
  ActBuildHive{}
  ActStay{}

def actionOfIndex(idx: Nat) -> Maybe<&2, Action>:
  match idx:
    case 0n:
      Some{ActMove{DirE{}}}
    case 1n:
      Some{ActMove{DirNE{}}}
    case 2n:
      Some{ActMove{DirNW{}}}
    case 3n:
      Some{ActMove{DirW{}}}
    case 4n:
      Some{ActMove{DirSW{}}}
    case 5n:
      Some{ActMove{DirSE{}}}
    case 6n:
      Some{ActAttack{DirE{}}}
    case 7n:
      Some{ActAttack{DirNE{}}}
    case 8n:
      Some{ActAttack{DirNW{}}}
    case 9n:
      Some{ActAttack{DirW{}}}
    case 10n:
      Some{ActAttack{DirSW{}}}
    case 11n:
      Some{ActAttack{DirSE{}}}
    case 12n:
      Some{ActForage{}}
    case 13n:
      Some{ActBuildWall{DirE{}}}
    case 14n:
      Some{ActBuildWall{DirNE{}}}
    case 15n:
      Some{ActBuildWall{DirNW{}}}
    case 16n:
      Some{ActBuildWall{DirW{}}}
    case 17n:
      Some{ActBuildWall{DirSW{}}}
    case 18n:
      Some{ActBuildWall{DirSE{}}}
    case 19n:
      Some{ActBuildHive{}}
    case 20n:
      Some{ActStay{}}
    case 21n+p:
      None{}

def indexOfAction(act: Action) -> Nat:
  match act:
    case ActMove{d}:
      directionToNat(d)
    case ActAttack{d}:
      Nat.add(6n, directionToNat(d))
    case ActForage{}:
      12n
    case ActBuildWall{d}:
      Nat.add(13n, directionToNat(d))
    case ActBuildHive{}:
      19n
    case ActStay{}:
      20n

def actionToOrder(coords: String, act: Action) -> Order:
  match act:
    case ActMove{d}:
      Order{"MOVE", coords, True{}, d}
    case ActAttack{d}:
      Order{"ATTACK", coords, True{}, d}
    case ActForage{}:
      Order{"FORAGE", coords, False{}, DirE{}}
    case ActBuildWall{d}:
      Order{"BUILD_WALL", coords, True{}, d}
    case ActBuildHive{}:
      Order{"BUILD_HIVE", coords, False{}, DirE{}}
    case ActStay{}:
      Order{"STAY", coords, False{}, DirE{}}

def orderToActionMatch(
  isMove: Bool,
  isAttack: Bool,
  isForage: Bool,
  isBuildWall: Bool,
  isBuildHive: Bool,
  isStay: Bool,
  hasDir: Bool,
  dir: Direction
) -> Maybe<&2, Action>:
  match isMove:
    case True{}:
      match hasDir:
        case True{}:
          Some{ActMove{dir}}
        case False{}:
          None{}
    case False{}:
      match isAttack:
        case True{}:
          match hasDir:
            case True{}:
              Some{ActAttack{dir}}
            case False{}:
              None{}
        case False{}:
          match isForage:
            case True{}:
              Some{ActForage{}}
            case False{}:
              match isBuildWall:
                case True{}:
                  match hasDir:
                    case True{}:
                      Some{ActBuildWall{dir}}
                    case False{}:
                      None{}
                case False{}:
                  match isBuildHive:
                    case True{}:
                      Some{ActBuildHive{}}
                    case False{}:
                      match isStay:
                        case True{}:
                          Some{ActStay{}}
                        case False{}:
                          None{}

def orderToAction(o: Order) -> Maybe<&2, Action>:
  match o:
    case Order{+kind, coords, hasDir, dir}:
      orderToActionMatch(
        String.eq(kind, "MOVE"),
        String.eq(kind, "ATTACK"),
        String.eq(kind, "FORAGE"),
        String.eq(kind, "BUILD_WALL"),
        String.eq(kind, "BUILD_HIVE"),
        String.eq(kind, "STAY"),
        hasDir,
        dir)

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

def lookupNeighbor(m: Map<&2, Maybe<&2, HexCell>>, c: Coords, d: Direction) -> Maybe<&2, HexCell>:
  lookupCell(m, coordsShow(step(c, d)))

def isTerrainWalkable(t: Terrain) -> Bool:
  match t:
    case TerrainEmpty{}:
      True{}
    case TerrainField{}:
      True{}
    case TerrainRock{}:
      False{}

def isEntNone(k: EntityKind) -> Bool:
  match k:
    case EntNone{}:
      True{}
    case _:
      False{}

def isWalkableCell(cell: Maybe<&2, HexCell>) -> Bool:
  match cell:
    case None{}:
      False{}
    case Some{HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      Bool.and(isTerrainWalkable(terrain), isEntNone(entKind))

def isEnemyBeeOrWall(k: EntityKind, entPlayer: U32, myPlayer: U32) -> Bool:
  match k:
    case EntBee{}:
      U32.is_ne(entPlayer, myPlayer)
    case EntWall{}:
      U32.is_ne(entPlayer, myPlayer)
    case _:
      False{}

def isAttackableCell(cell: Maybe<&2, HexCell>, myPlayer: U32) -> Bool:
  match cell:
    case None{}:
      False{}
    case Some{HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      isEnemyBeeOrWall(entKind, entPlayer, myPlayer)

def isFriendlyHiveCell(cell: Maybe<&2, HexCell>, myPlayer: U32) -> Bool:
  match cell:
    case None{}:
      False{}
    case Some{HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      match entKind:
        case EntHive{}:
          U32.is_eq(entPlayer, myPlayer)
        case _:
          False{}

def hasAdjacentFriendlyHive(+m: Map<&2, Maybe<&2, HexCell>>, +c: Coords, +myPlayer: U32) -> Bool:
  Bool.or(isFriendlyHiveCell(lookupNeighbor(m, c, DirE{}), myPlayer),
    Bool.or(isFriendlyHiveCell(lookupNeighbor(m, c, DirNE{}), myPlayer),
      Bool.or(isFriendlyHiveCell(lookupNeighbor(m, c, DirNW{}), myPlayer),
        Bool.or(isFriendlyHiveCell(lookupNeighbor(m, c, DirW{}), myPlayer),
          Bool.or(isFriendlyHiveCell(lookupNeighbor(m, c, DirSW{}), myPlayer),
            isFriendlyHiveCell(lookupNeighbor(m, c, DirSE{}), myPlayer))))))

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

def canForage(+m: Map<&2, Maybe<&2, HexCell>>, bee: BeeInfo, myPlayer: U32) -> Bool:
  match bee:
    case BeeInfo{coords, coordStr, hasFlower}:
      match hasFlower:
        case True{}:
          hasAdjacentFriendlyHive(m, coords, myPlayer)
        case False{}:
          cellHasFlowers(lookupCell(m, coordStr))

def isEmptyTerrainCell(cell: Maybe<&2, HexCell>) -> Bool:
  match cell:
    case None{}:
      False{}
    case Some{HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      match terrain:
        case TerrainEmpty{}:
          True{}
        case _:
          False{}

def hasAdjacentFlowerField(+m: Map<&2, Maybe<&2, HexCell>>, +c: Coords) -> Bool:
  Bool.or(cellHasFlowers(lookupNeighbor(m, c, DirE{})),
    Bool.or(cellHasFlowers(lookupNeighbor(m, c, DirNE{})),
      Bool.or(cellHasFlowers(lookupNeighbor(m, c, DirNW{})),
        Bool.or(cellHasFlowers(lookupNeighbor(m, c, DirW{})),
          Bool.or(cellHasFlowers(lookupNeighbor(m, c, DirSW{})),
            cellHasFlowers(lookupNeighbor(m, c, DirSE{})))))))

def allHivesFar(hives: List<&2, HiveInfo>, +c: Coords, +minDist: Nat) -> Bool:
  match hives:
    case Nil{}:
      True{}
    case Con{HiveInfo{hc, hcs}, rest}:
      Bool.and(Nat.is_ge(hexDistance(c, hc), minDist), allHivesFar(rest, c, minDist))

def canBuildHive(
  canAfford: Bool,
  hasFlower: Bool,
  +m: Map<&2, Maybe<&2, HexCell>>,
  +c: Coords,
  coordStr: String,
  +hives: List<&2, HiveInfo>
) -> Bool:
  Bool.and(canAfford,
    Bool.and(Bool.not(hasFlower),
      Bool.and(Nat.is_lt(List.length(&2, HiveInfo, hives), 8n),
        Bool.and(allHivesFar(hives, c, 2n),
          hasAdjacentFlowerField(m, c)))))

# Produces the 21-element boolean action mask:
#   0..5   : MOVE E, NE, NW, W, SW, SE
#   6..11  : ATTACK E, NE, NW, W, SW, SE
#   12     : FORAGE (gather flower OR deliver to adjacent friendly hive)
#   13..18 : BUILD_WALL E, NE, NW, W, SW, SE (walkable neighbor & myResources >= wallCost)
#   19     : BUILD_HIVE (affordable, no flower, >=2 from hives, <6 hives, adj field)
#   20     : STAY (no-op / guard current hex, always legal)
def legalActions(state: FullGameState, +bee: BeeInfo) -> List<&2, Bool>:
  match state:
    case FullGameState{turn, maxTurns, beeCost, hiveCost, wallCost, numPlayers, +myPlayer, +myResources, +hexMap, cells, myBees, +myHives}:
      match bee:
        case BeeInfo{+c, +coordStr, +hasFlower}:
          +mE : Bool = isWalkableCell(lookupNeighbor(hexMap, c, DirE{}))
          +mNE : Bool = isWalkableCell(lookupNeighbor(hexMap, c, DirNE{}))
          +mNW : Bool = isWalkableCell(lookupNeighbor(hexMap, c, DirNW{}))
          +mW : Bool = isWalkableCell(lookupNeighbor(hexMap, c, DirW{}))
          +mSW : Bool = isWalkableCell(lookupNeighbor(hexMap, c, DirSW{}))
          +mSE : Bool = isWalkableCell(lookupNeighbor(hexMap, c, DirSE{}))
          aE : Bool = isAttackableCell(lookupNeighbor(hexMap, c, DirE{}), myPlayer)
          aNE : Bool = isAttackableCell(lookupNeighbor(hexMap, c, DirNE{}), myPlayer)
          aNW : Bool = isAttackableCell(lookupNeighbor(hexMap, c, DirNW{}), myPlayer)
          aW : Bool = isAttackableCell(lookupNeighbor(hexMap, c, DirW{}), myPlayer)
          aSW : Bool = isAttackableCell(lookupNeighbor(hexMap, c, DirSW{}), myPlayer)
          aSE : Bool = isAttackableCell(lookupNeighbor(hexMap, c, DirSE{}), myPlayer)
          fg : Bool = canForage(hexMap, bee, myPlayer)
          +canWall : Bool = U32.is_ge(myResources, wallCost)
          wE : Bool = Bool.and(canWall, mE)
          wNE : Bool = Bool.and(canWall, mNE)
          wNW : Bool = Bool.and(canWall, mNW)
          wW : Bool = Bool.and(canWall, mW)
          wSW : Bool = Bool.and(canWall, mSW)
          wSE : Bool = Bool.and(canWall, mSE)
          bh : Bool = canBuildHive(U32.is_ge(myResources, hiveCost), hasFlower, hexMap, c, coordStr, myHives)
          [mE, mNE, mNW, mW, mSW, mSE, aE, aNE, aNW, aW, aSW, aSE, fg, wE, wNE, wNW, wW, wSW, wSE, bh, True{}]
