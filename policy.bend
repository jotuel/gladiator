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

# ============================================================================
# Macro-Economy Gating MLP (10 -> 8 -> 2) reusing matVec
# ============================================================================

type MacroNetwork is Type:
  MacroNetwork{
    mw1: List<&1, A.F32Array>,
    mb1: List<&2, F32>,
    mw2: List<&1, A.F32Array>,
    mb2: List<&2, F32>
  }

def forwardMacroDone(
  mw1b: List<&1, A.F32Array>,
  mb1: List<&2, F32>,
  mb2: List<&2, F32>,
  r2: List<&1, A.F32Array> & A.F32Array & List<&2, F32>
) -> MacroNetwork & List<&2, F32>:
  (mw2b, h1b, logits) = r2
  (MacroNetwork{mw1b, mb1, mw2b, mb2}, logits)

def forwardMacroL2(
  mb1: List<&2, F32>,
  mw2: List<&1, A.F32Array>,
  +mb2: List<&2, F32>,
  r1: List<&1, A.F32Array> & A.F32Array & List<&2, F32>
) -> MacroNetwork & List<&2, F32>:
  (mw1b, x1, h1List) = r1
  h1Arr : A.F32Array = A.from_list(h1List)
  forwardMacroDone(mw1b, mb1, mb2, matVec(mw2, h1Arr, mb2, False{}))

def forwardMacro(x: List<&2, I32>, mnet: MacroNetwork) -> MacroNetwork & List<&2, F32>:
  match mnet:
    case MacroNetwork{mw1, +mb1, mw2, mb2}:
      xArr : A.F32Array = featuresToF32Array(x)
      forwardMacroL2(mb1, mw2, mb2, matVec(mw1, xArr, mb1, True{}))

# ============================================================================
# NaN-Safe Proven Action-Masked Argmax over F32
# ============================================================================

def maskAt(mask: List<&2, Bool>, idx: Nat) -> Bool:
  match mask idx:
    case Nil{} _:
      False{}
    case Con{b, rest} 0n:
      b
    case Con{b, rest} 1n+p:
      maskAt(rest, p)

def hasLegalPair(logits: List<&2, F32>, mask: List<&2, Bool>) -> Bool:
  match logits mask:
    case Nil{} _:
      False{}
    case _ Nil{}:
      False{}
    case Con{s, lrest} Con{legal, mrest}:
      match legal:
        case True{}:
          True{}
        case False{}:
          hasLegalPair(lrest, mrest)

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

type BestChoice is Data:
  BestChoice{idx: Nat, score: F32}

def pickBetterGt(gt: Bool, score: F32, tIdx: Nat, tScore: F32) -> BestChoice:
  match gt:
    case True{}:
      BestChoice{1n+tIdx, tScore}
    case False{}:
      BestChoice{0n, score}

def pickBetter(+score: F32, tailRes: Maybe<&2, BestChoice>) -> BestChoice:
  match tailRes:
    case None{}:
      BestChoice{0n, score}
    case Some{BestChoice{tIdx, +tScore}}:
      pickBetterGt(f32Better(tScore, score), score, tIdx, tScore)

def shiftBest(tailRes: Maybe<&2, BestChoice>) -> Maybe<&2, BestChoice>:
  match tailRes:
    case None{}:
      None{}
    case Some{BestChoice{tIdx, tScore}}:
      Some{BestChoice{1n+tIdx, tScore}}

def maskedArgmaxPair(logits: List<&2, F32>, mask: List<&2, Bool>) -> Maybe<&2, BestChoice>:
  match logits mask:
    case Nil{} _:
      None{}
    case _ Nil{}:
      None{}
    case Con{score, lrest} Con{True{}, mrest}:
      Some{pickBetter(score, maskedArgmaxPair(lrest, mrest))}
    case Con{score, lrest} Con{False{}, mrest}:
      shiftBest(maskedArgmaxPair(lrest, mrest))

def bestChoiceIdx(m: Maybe<&2, BestChoice>) -> Maybe<&2, Nat>:
  match m:
    case None{}:
      None{}
    case Some{BestChoice{idx, score}}:
      Some{idx}

def maskedArgmax(logits: List<&2, F32>, mask: List<&2, Bool>) -> Maybe<&2, Nat>:
  bestChoiceIdx(maskedArgmaxPair(logits, mask))

def collectLegalChoicesGo(logits: List<&2, F32>, mask: List<&2, Bool>, +idx: Nat) -> List<&2, BestChoice>:
  match logits mask:
    case Nil{} _:
      Nil{}
    case _ Nil{}:
      Nil{}
    case Con{score, lrest} Con{True{}, mrest}:
      Con{BestChoice{idx, score}, collectLegalChoicesGo(lrest, mrest, 1n+idx)}
    case Con{score, lrest} Con{False{}, mrest}:
      collectLegalChoicesGo(lrest, mrest, 1n+idx)

def insertBestChoice(item: BestChoice, sorted: List<&2, BestChoice>) -> List<&2, BestChoice>:
  match item sorted:
    case item Nil{}:
      Con{item, Nil{}}
    case BestChoice{+i1, +s1} Con{BestChoice{+i2, +s2}, +t}:
      Bool.pick(
        List<&2, BestChoice>,
        f32Better(s1, s2),
        Con{BestChoice{i1, s1}, Con{BestChoice{i2, s2}, t}},
        Con{BestChoice{i2, s2}, insertBestChoice(BestChoice{i1, s1}, t)})

def sortBestChoices(xs: List<&2, BestChoice>) -> List<&2, BestChoice>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{h, t}:
      insertBestChoice(h, sortBestChoices(t))

def bestChoiceIndices(xs: List<&2, BestChoice>) -> List<&2, Nat>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{BestChoice{idx, score}, t}:
      Con{idx, bestChoiceIndices(t)}

def rankedMaskedActions(logits: List<&2, F32>, mask: List<&2, Bool>) -> List<&2, Nat>:
  bestChoiceIndices(sortBestChoices(collectLegalChoicesGo(logits, mask, 0n)))

# Helper predicate for formal laws:
# Returns True iff result is Some{i} with maskAt(mask, i) == True{}, OR result is None{}.
def choiceRespectsMask(mask: List<&2, Bool>, res: Maybe<&2, Nat>) -> Bool:
  match res:
    case None{}:
      True{}
    case Some{idx}:
      maskAt(mask, idx)

# Helper predicate for completeness:
# Returns True iff result is Some{i} with maskAt(mask, i) == True{}.
def choiceIsLegalSome(mask: List<&2, Bool>, res: Maybe<&2, Nat>) -> Bool:
  match res:
    case None{}:
      False{}
    case Some{idx}:
      maskAt(mask, idx)
