import Base

# ============================================================================
# Fixed-Point Signed Integer (Q10: 1.0 = 1024)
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

def i32Negate(x: I32) -> I32:
  match x:
    case I32{neg, mag}:
      i32Make(Bool.not(neg), mag)

def i32AddSame(neg: Bool, ma: U32, mb: U32) -> I32:
  i32Make(neg, U32.add(ma, mb))

def i32AddDiff(na: Bool, nb: Bool, +ma: U32, +mb: U32) -> I32:
  Bool.pick(
    I32,
    U32.is_ge(ma, mb),
    i32Make(na, U32.sub(ma, mb)),
    i32Make(nb, U32.sub(mb, ma)))

def i32Add(a: I32, b: I32) -> I32:
  match a b:
    case I32{False{}, ma} I32{False{}, mb}:
      i32AddSame(False{}, ma, mb)
    case I32{True{}, ma} I32{True{}, mb}:
      i32AddSame(True{}, ma, mb)
    case I32{False{}, ma} I32{True{}, mb}:
      i32AddDiff(False{}, True{}, ma, mb)
    case I32{True{}, ma} I32{False{}, mb}:
      i32AddDiff(True{}, False{}, ma, mb)

def i32Sub(a: I32, b: I32) -> I32:
  i32Add(a, i32Negate(b))

def i32MulQ10(a: I32, b: I32) -> I32:
  match a b:
    case I32{na, ma} I32{nb, mb}:
      prod : U32 = U32.mul(ma, mb)
      scaled : U32 = U32.shrn(prod, 10n)
      i32Make(Bool.xor(na, nb), scaled)

def i32Relu(x: I32) -> I32:
  match x:
    case I32{True{}, mag}:
      I32{False{}, 0}
    case I32{False{}, mag}:
      I32{False{}, mag}

def i32Gt(a: I32, b: I32) -> Bool:
  match a b:
    case I32{False{}, ma} I32{True{}, mb}:
      Bool.or(U32.is_ne(ma, 0), U32.is_ne(mb, 0))
    case I32{True{}, ma} I32{False{}, mb}:
      False{}
    case I32{False{}, ma} I32{False{}, mb}:
      U32.is_gt(ma, mb)
    case I32{True{}, ma} I32{True{}, mb}:
      U32.is_lt(ma, mb)

# ============================================================================
# 2-Layer MLP Forward Pass (42 -> 32 -> 32 -> 20)
# ============================================================================

type Network is Data:
  Network{
    w1: List<&2, List<&2, I32>>,
    b1: List<&2, I32>,
    w2: List<&2, List<&2, I32>>,
    b2: List<&2, I32>,
    w3: List<&2, List<&2, I32>>,
    b3: List<&2, I32>
  }

def dotAcc(xs: List<&2, I32>, ws: List<&2, I32>, acc: I32) -> I32:
  match xs ws:
    case Nil{} _:
      acc
    case _ Nil{}:
      acc
    case Con{x, xrest} Con{w, wrest}:
      dotAcc(xrest, wrest, i32Add(acc, i32MulQ10(x, w)))

def dot(xs: List<&2, I32>, ws: List<&2, I32>) -> I32:
  dotAcc(xs, ws, i32Zero())

def matVec(rows: List<&2, List<&2, I32>>, +xs: List<&2, I32>, biases: List<&2, I32>) -> List<&2, I32>:
  match rows biases:
    case Nil{} _:
      Nil{}
    case _ Nil{}:
      Nil{}
    case Con{row, rrest} Con{b, brest}:
      Con{i32Add(dot(xs, row), b), matVec(rrest, xs, brest)}

def reluVec(xs: List<&2, I32>) -> List<&2, I32>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{x, rest}:
      Con{i32Relu(x), reluVec(rest)}

def forward(x: List<&2, I32>, net: Network) -> List<&2, I32>:
  match net:
    case Network{w1, b1, w2, b2, w3, b3}:
      h1 : List<&2, I32> = reluVec(matVec(w1, x, b1))
      h2 : List<&2, I32> = reluVec(matVec(w2, h1, b2))
      matVec(w3, h2, b3)

# ============================================================================
# Proven Action-Masked Argmax
# ============================================================================

def maskAt(mask: List<&2, Bool>, idx: Nat) -> Bool:
  match mask idx:
    case Nil{} _:
      False{}
    case Con{b, rest} 0n:
      b
    case Con{b, rest} 1n+p:
      maskAt(rest, p)

def hasLegalPair(logits: List<&2, I32>, mask: List<&2, Bool>) -> Bool:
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

type BestChoice is Data:
  BestChoice{idx: Nat, score: I32}

def pickBetterGt(gt: Bool, score: I32, tIdx: Nat, tScore: I32) -> BestChoice:
  match gt:
    case True{}:
      BestChoice{1n+tIdx, tScore}
    case False{}:
      BestChoice{0n, score}

def pickBetter(+score: I32, tailRes: Maybe<&2, BestChoice>) -> BestChoice:
  match tailRes:
    case None{}:
      BestChoice{0n, score}
    case Some{BestChoice{tIdx, +tScore}}:
      pickBetterGt(i32Gt(tScore, score), score, tIdx, tScore)

def shiftBest(tailRes: Maybe<&2, BestChoice>) -> Maybe<&2, BestChoice>:
  match tailRes:
    case None{}:
      None{}
    case Some{BestChoice{tIdx, tScore}}:
      Some{BestChoice{1n+tIdx, tScore}}

def maskedArgmaxPair(logits: List<&2, I32>, mask: List<&2, Bool>) -> Maybe<&2, BestChoice>:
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

def maskedArgmax(logits: List<&2, I32>, mask: List<&2, Bool>) -> Maybe<&2, Nat>:
  bestChoiceIdx(maskedArgmaxPair(logits, mask))

def collectLegalChoicesGo(logits: List<&2, I32>, mask: List<&2, Bool>, +idx: Nat) -> List<&2, BestChoice>:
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
        i32Gt(s1, s2),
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

def rankedMaskedActions(logits: List<&2, I32>, mask: List<&2, Bool>) -> List<&2, Nat>:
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
