"""
Modular Exponentiation and RSA-CRT Signature Generator
"""

from montgomery import W, int_to_words, words_to_int, calc_n_prime, montgomery_mult

def mod_exp(base, exp, mod, s):
    """
    Computes (base ^ exp) mod mod using Montgomery Square-and-Multiply.
    """
    r = 1 << (s * W)
    base_bar = (base * r) % mod
    acc_bar = r % mod

    mod_words = int_to_words(mod, s)
    n_prime = calc_n_prime(mod_words[0])
    base_bar_words = int_to_words(base_bar, s)
    acc_bar_words = int_to_words(acc_bar, s)

    exp_bits = bin(exp)[2:]
    for bit in exp_bits:
        # Square
        acc_bar_words = montgomery_mult(acc_bar_words, acc_bar_words, mod_words, n_prime, s)
        # Multiply
        if bit == '1':
            acc_bar_words = montgomery_mult(acc_bar_words, base_bar_words, mod_words, n_prime, s)

    # Convert out of Montgomery domain
    one_words = int_to_words(1, s)
    res_words = montgomery_mult(acc_bar_words, one_words, mod_words, n_prime, s)
    return words_to_int(res_words)

def rsa_crt_sign(message_hash, p, q, dp, dq, qinv, s):
    """
    Generates RSA signature using Chinese Remainder Theorem (Garner's formula):
      sp = (m mod p)^dp mod p
      sq = (m mod q)^dq mod q
      h  = qinv * (sp - sq) mod p
      s  = sq + h * q
    """
    mp = message_hash % p
    mq = message_hash % q

    sp = mod_exp(mp, dp, p, s)
    sq = mod_exp(mq, dq, q, s)

    diff = (sp - sq) % p
    h = (diff * qinv) % p
    signature = sq + h * q
    return signature
