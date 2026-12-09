import Base
import bend-kit-f32array@0.2.5.0/f32array.bend as A

# ============================================================================
# Fixed-Point Signed Integer (Q10: 1.0 = 1024)
# Kept for features.bend and LAWS.bend golden feature vectors.
# Canonical representation: mag == 0 always has neg = False{}
# ============================================================================

type I32 is Data:
  I32{neg: Bool, mag: U32}

def i32Zero() -> I32:
  I32{False{}, 0}

def i32One() -> I32:
  I32{False{}, 1024}

def i32Make(neg: Bool, +mag: U32) -> I32:
  Bool.pick(I32, U32.is_zero(mag), I32{False{}, 0}, I32{neg, mag})

def i32Pos(mag: U32) -> I32:
  I32{False{}, mag}

def i32Neg(mag: U32) -> I32:
  i32Make(True{}, mag)

def i32ToF32(x: I32) -> F32:
  match x:
    case I32{False{}, mag}:
      F32.div(U32.to_f32(mag), 1024.0)
    case I32{True{}, mag}:
      F32.neg(F32.div(U32.to_f32(mag), 1024.0))

def featuresToF32List(xs: List<&2, I32>) -> List<&2, F32>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{h, t}:
      Con{i32ToF32(h), featuresToF32List(t)}

def featuresToF32Array(xs: List<&2, I32>) -> A.F32Array:
  A.from_list(featuresToF32List(xs))

# ============================================================================
# BF16 Hex Decoder (4 hex chars per BF16 -> upper 16 bits of IEEE 754 F32)
# Decoded once at bot startup into packed bend-kit f32array matrices.
# ============================================================================

def hexNibble(c: Char) -> U32:
  +u : U32 = Char.to_u32(c)
  Bool.pick(
    U32,
    U32.is_le(u, 57),
    U32.sub(u, 48),
    Bool.pick(
      U32,
      U32.is_le(u, 70),
      U32.sub(u, 55),
      U32.sub(u, 87)))

def bf16ToF32(c0: Char, c1: Char, c2: Char, c3: Char) -> F32:
  n0 : U32 = hexNibble(c0)
  n1 : U32 = hexNibble(c1)
  n2 : U32 = hexNibble(c2)
  n3 : U32 = hexNibble(c3)
  hi16 : U32 = U32.or(
    U32.or(U32.shln(n0, 12n), U32.shln(n1, 8n)),
    U32.or(U32.shln(n2, 4n), n3))
  A.of_bits(U32.shln(hi16, 16n))

def decodeBf16List(s: String) -> List<&2, F32>:
  match s:
    case SNil{}:
      Nil{}
    case SCon{c0, r1}:
      match r1:
        case SNil{}:
          Nil{}
        case SCon{c1, r2}:
          match r2:
            case SNil{}:
              Nil{}
            case SCon{c2, r3}:
              match r3:
                case SNil{}:
                  Nil{}
                case SCon{c3, rest}:
                  Con{bf16ToF32(c0, c1, c2, c3), decodeBf16List(rest)}

def decodeBf16Array(s: String) -> A.F32Array:
  A.from_list(decodeBf16List(s))

def decodeBf16Matrix(rows: List<&2, String>) -> List<&1, A.F32Array>:
  match rows:
    case Nil{}:
      Nil{}
    case Con{row, rest}:
      Con{decodeBf16Array(row), decodeBf16Matrix(rest)}

# ============================================================================
# 2-Layer F32 MLP Forward Pass (42 -> H1 -> H2 -> 20) backed by f32array
# ============================================================================

type Network is Type:
  Network{
    w1: List<&1, A.F32Array>,
    b1: List<&2, F32>,
    w2: List<&1, A.F32Array>,
    b2: List<&2, F32>,
    w3: List<&1, A.F32Array>,
    b3: List<&2, F32>
  }

def f32Relu(+x: F32) -> F32:
  Bool.pick(F32, F32.is_gt(x, 0.0), x, 0.0)

def unwrapDot(d: Maybe<&2, F32>) -> F32:
  match d:
    case None{}:
      0.0
    case Some{v}:
      v

def revRows(xs: List<&1, A.F32Array>, acc: List<&1, A.F32Array>) -> List<&1, A.F32Array>:
  match xs:
    case Nil{}:
      acc
    case Con{h, t}:
      revRows(t, Con{h, acc})

def revF32(xs: List<&2, F32>, acc: List<&2, F32>) -> List<&2, F32>:
  match xs:
    case Nil{}:
      acc
    case Con{h, t}:
      revF32(t, Con{h, acc})

def matVecCell(
  r: A.F32Array & A.F32Array & Maybe<&2, F32>,
  b: F32,
  applyRelu: Bool
) -> A.F32Array & A.F32Array & F32:
  (row2, x2, dotOpt) = r
  +sum : F32 = F32.add(unwrapDot(dotOpt), b)
  val : F32 = Bool.pick(F32, applyRelu, f32Relu(sum), sum)
  (row2, x2, val)

def matVecLoop(
  rows: List<&1, A.F32Array>,
  biases: List<&2, F32>,
  +applyRelu: Bool,
  prev: A.F32Array & A.F32Array & F32,
  rowsAcc: List<&1, A.F32Array>,
  valsAcc: List<&2, F32>
) -> List<&1, A.F32Array> & A.F32Array & List<&2, F32>:
  match rows biases:
    case Nil{} _:
      (prevRow, x, prevVal) = prev
      (revRows(Con{prevRow, rowsAcc}, Nil{}), x, revF32(Con{prevVal, valsAcc}, Nil{}))
    case rows2 Nil{}:
      (prevRow, x, prevVal) = prev
      (revRows(Con{prevRow, rowsAcc}, rows2), x, revF32(Con{prevVal, valsAcc}, Nil{}))
    case Con{row, rrest} Con{b, brest}:
      (prevRow, x, prevVal) = prev
      matVecLoop(rrest, brest, applyRelu, matVecCell(A.dot(row, x), b, applyRelu), Con{prevRow, rowsAcc}, Con{prevVal, valsAcc})

def matVec(
  rows: List<&1, A.F32Array>,
  x: A.F32Array,
  biases: List<&2, F32>,
  +applyRelu: Bool
) -> List<&1, A.F32Array> & A.F32Array & List<&2, F32>:
  match rows biases:
    case Nil{} _:
      (Nil{}, x, Nil{})
    case rows2 Nil{}:
      (rows2, x, Nil{})
    case Con{row, rrest} Con{b, brest}:
      matVecLoop(rrest, brest, applyRelu, matVecCell(A.dot(row, x), b, applyRelu), Nil{}, Nil{})

def forwardDone(
  w1b: List<&1, A.F32Array>,
  b1: List<&2, F32>,
  w2b: List<&1, A.F32Array>,
  b2: List<&2, F32>,
  b3: List<&2, F32>,
  r3: List<&1, A.F32Array> & A.F32Array & List<&2, F32>
) -> Network & List<&2, F32>:
  (w3b, h2b, logits) = r3
  (Network{w1b, b1, w2b, b2, w3b, b3}, logits)

def forwardL3(
  w1b: List<&1, A.F32Array>,
  b1: List<&2, F32>,
  b2: List<&2, F32>,
  w3: List<&1, A.F32Array>,
  +b3: List<&2, F32>,
  r2: List<&1, A.F32Array> & A.F32Array & List<&2, F32>
) -> Network & List<&2, F32>:
  (w2b, h1b, h2List) = r2
  h2Arr : A.F32Array = A.from_list(h2List)
  forwardDone(w1b, b1, w2b, b2, b3, matVec(w3, h2Arr, b3, False{}))

def forwardL2(
  b1: List<&2, F32>,
  w2: List<&1, A.F32Array>,
  +b2: List<&2, F32>,
  w3: List<&1, A.F32Array>,
  b3: List<&2, F32>,
  r1: List<&1, A.F32Array> & A.F32Array & List<&2, F32>
) -> Network & List<&2, F32>:
  (w1b, x1, h1List) = r1
  h1Arr : A.F32Array = A.from_list(h1List)
  forwardL3(w1b, b1, b2, w3, b3, matVec(w2, h1Arr, b2, True{}))

def forward(x: List<&2, I32>, net: Network) -> Network & List<&2, F32>:
  match net:
    case Network{w1, +b1, w2, b2, w3, b3}:
      xArr : A.F32Array = featuresToF32Array(x)
      forwardL2(b1, w2, b2, w3, b3, matVec(w1, xArr, b1, True{}))

def firstF32(xs: List<&2, F32>) -> F32:
  match xs:
    case Nil{}:
      0.0
    case Con{v, rest}:
      v

def forwardPairScoreAdd(base: F32, res: Network & List<&2, F32>) -> Network & F32:
  (net2, logits) = res
  (net2, F32.add(base, firstF32(logits)))

def f32At(xs: List<&2, F32>, idx: Nat) -> F32:
  match xs idx:
    case Nil{} _:
      0.0
    case Con{h, t} 0n:
      h
    case Con{h, t} 1n+p:
      f32At(t, p)

def baseMacroScoreF(
  +f0: F32, +f1: F32, +f2: F32, +f3: F32, +f4: F32, +f5: F32,
  +f6: F32, +f7: F32, +f8: F32, +f9: F32, +f10: F32, +f11: F32,
  +f12: F32, +f13: F32, +f14: F32, +f15: F32, +f16: F32, +f17: F32,
  +f18: F32, +f19: F32, +f21: F32
) -> F32:
  # 1. DELIVER (f5 > 0.5)
  delivSc : F32 = F32.add(
    F32.sub(F32.sub(24.0, F32.mul(f6, 2.0)), F32.mul(f7, 0.3)),
    Bool.pick(F32, F32.is_gt(f21, 0.5), 4.0, 0.0))
  # 2. STAY (f5 < -0.5)
  staySc : F32 = Bool.pick(
    F32,
    Bool.and(F32.is_le(f12, 0.16), F32.is_le(f9, 0.13)),
    10.5,
    F32.neg(3.0))
  # 3. CARRYING ENEMY (f2 > 0.5)
  carryEnSc : F32 = Bool.pick(
    F32,
    F32.is_gt(f21, 0.5),
    21.0,
    Bool.pick(
      F32,
      F32.is_le(f6, 0.13),
      F32.sub(12.5, F32.mul(f6, 16.0)),
      F32.sub(4.0, F32.mul(f6, 8.0))))
  # 4. HIVE SITE (f1 > 0.5)
  +nHives : F32 = F32.mul(f16, 8.0)
  +numPlayers : F32 = F32.mul(f18, 6.0)
  nBees : F32 = F32.mul(f19, 32.0)
  maxHives : F32 = Bool.pick(F32, F32.is_ge(numPlayers, 3.5), 3.0, 5.0)
  hiveCutoffP : F32 = Bool.pick(
    F32,
    F32.is_ge(numPlayers, 5.5),
    0.20,
    Bool.pick(F32, F32.is_ge(numPlayers, 3.5), 0.22, 0.26))
  minBees : F32 = Bool.pick(
    F32,
    F32.is_ge(nHives, 0.5),
    F32.add(4.0, F32.mul(F32.sub(nHives, 1.0), 5.0)),
    1.0)
  canExpand : Bool = Bool.and(
    F32.is_gt(f15, 0.5),
    Bool.and(
      F32.is_lt(nHives, F32.sub(maxHives, 0.1)),
      Bool.and(F32.is_ge(nBees, F32.sub(minBees, 0.1)), F32.is_lt(f17, hiveCutoffP))))
  hiveSc : F32 = Bool.pick(
    F32,
    canExpand,
    F32.add(
      F32.sub(F32.add(18.0, F32.mul(f14, 2.0)), F32.mul(f6, 2.0)),
      Bool.pick(F32, F32.is_gt(f21, 0.5), 3.0, 0.0)),
    F32.neg(6.0))
  # 5. FIELD (f0 > 0.5)
  isOneFl : Bool = Bool.and(F32.is_gt(f11, 0.5), F32.is_lt(f13, 0.5))
  fieldSc : F32 = Bool.pick(
    F32,
    isOneFl,
    F32.sub(F32.sub(2.0, F32.mul(f6, 2.0)), F32.mul(f8, 1.0)),
    F32.add(
      F32.add(F32.sub(F32.sub(12.0, F32.mul(f6, 4.0)), F32.mul(f8, 1.5)), F32.mul(f10, 1.5)),
      Bool.pick(F32, F32.is_gt(f21, 0.5), 3.0, 0.0)))
  # 6. FRONTIER (f4 > 0.5)
  frontSc : F32 = F32.sub(5.0, F32.mul(f6, 2.0))
  # 7. EMPTY ENEMY (f3 > 0.5)
  emptyEnSc : F32 = F32.sub(0.5, F32.mul(f6, 4.0))
  Bool.pick(
    F32, F32.is_gt(f5, 0.5), delivSc,
    Bool.pick(
      F32, F32.is_lt(f5, F32.neg(0.5)), staySc,
      Bool.pick(
        F32, F32.is_gt(f2, 0.5), carryEnSc,
        Bool.pick(
          F32, F32.is_gt(f1, 0.5), hiveSc,
          Bool.pick(
            F32, F32.is_gt(f0, 0.5), fieldSc,
            Bool.pick(
              F32, F32.is_gt(f4, 0.5), frontSc,
              Bool.pick(F32, F32.is_gt(f3, 0.5), emptyEnSc, 0.0)))))))

def baseMacroScoreList(fs: List<&2, F32>) -> F32:
  match fs:
    case Con{f0, Con{f1, Con{f2, Con{f3, Con{f4, Con{f5, Con{f6, Con{f7, Con{f8, Con{f9, Con{f10, Con{f11, Con{f12, Con{f13, Con{f14, Con{f15, Con{f16, Con{f17, Con{f18, Con{f19, Con{f20, Con{f21, rest}}}}}}}}}}}}}}}}}}}}}}:
      baseMacroScoreF(f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f21)
    case _:
      0.0

def baseMacroScore(x: List<&2, I32>) -> F32:
  baseMacroScoreList(featuresToF32List(x))

def forwardPairScore(+x: List<&2, I32>, net: Network) -> Network & F32:
  forwardPairScoreAdd(baseMacroScore(x), forward(x, net))

# ============================================================================
# NaN-Safe F32 Comparison
# ============================================================================

def f32IsNaN(+x: F32) -> Bool:
  Bool.not(F32.is_eq(x, x))

# Returns True iff cand is strictly better than cur (NaN is always lowest priority).
def f32Better(+cand: F32, +cur: F32) -> Bool:
  Bool.pick(
    Bool,
    f32IsNaN(cand),
    False{},
    Bool.pick(
      Bool,
      f32IsNaN(cur),
      True{},
      F32.is_gt(cand, cur)))
