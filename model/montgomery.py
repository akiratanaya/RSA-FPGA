"""
Word-Level CIOS Montgomery Multiplier Model
Reference: C. K. Koc, T. Acar, B. S. Kaliski Jr., IEEE Micro 1996
"""

W = 32
MASK32 = (1 << W) - 1

def int_to_words(val, num_words):
    words = []
    for _ in range(num_words):
        words.append(val & MASK32)
        val >>= W
    return words

def words_to_int(words):
    val = 0
    for i, w in enumerate(words):
        val |= (w << (i * W))
    return val

def calc_n_prime(n0):
    """
    Computes n'_0 = -n0^(-1) mod 2^32 using Newton-Raphson inversion.
    """
    x = 1
    for _ in range(5):
        x = (x * (2 - n0 * x)) & MASK32
    return (-x) & MASK32

def montgomery_mult(a_words, b_words, n_words, n_prime, s):
    """
    CIOS (Coarsely Integrated Operand Scanning) Montgomery Multiplication.
    Inputs:
      a_words, b_words: multiplicands (s words, 32-bit each)
      n_words         : modulus (s words, odd integer)
      n_prime         : -n[0]^(-1) mod 2^32
      s               : number of words (e.g. 32 for 1024-bit)
    Returns:
      result_words (s words)
    """
    t = [0] * (s + 2)

    for i in range(s):
        # Step 1: Multiplication step (t = t + a * b[i])
        c = 0
        b_i = b_words[i]
        for j in range(s):
            prod = t[j] + (a_words[j] * b_i) + c
            t[j] = prod & MASK32
            c = prod >> W
        
        sum_s = t[s] + c
        t[s] = sum_s & MASK32
        t[s + 1] = sum_s >> W

        # Step 2: Reduction step (t = (t + m * n) >> 32)
        m = (t[0] * n_prime) & MASK32
        prod = t[0] + (m * n_words[0])
        c = prod >> W

        for j in range(1, s):
            prod = t[j] + (m * n_words[j]) + c
            t[j - 1] = prod & MASK32
            c = prod >> W

        sum_s = t[s] + c
        t[s - 1] = sum_s & MASK32
        sum_s1 = t[s + 1] + (sum_s >> W)
        t[s] = sum_s1 & MASK32
        t[s + 1] = sum_s1 >> W

    # Step 3: Final conditional subtraction (t >= n)
    val = words_to_int(t[:s + 2])
    n_val = words_to_int(n_words)
    while val >= n_val:
        val -= n_val

    return int_to_words(val, s)
