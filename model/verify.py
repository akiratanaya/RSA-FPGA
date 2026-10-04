"""
Self-checking verification script for Montgomery multiplier and RSA-CRT models.
"""

import random
from montgomery import W, int_to_words, words_to_int, calc_n_prime, montgomery_mult
from rsa_crt import mod_exp, rsa_crt_sign

def is_prime(num, k=25):
    if num in (2, 3): return True
    if num <= 1 or num % 2 == 0: return False
    r, d = 0, num - 1
    while d % 2 == 0:
        r += 1
        d //= 2
    for _ in range(k):
        a = random.randrange(2, num - 1)
        x = pow(a, d, num)
        if x == 1 or x == num - 1:
            continue
        for _ in range(r - 1):
            x = pow(x, 2, num)
            if x == num - 1:
                break
        else:
            return False
    return True

def generate_prime(bits):
    while True:
        candidate = (random.getrandbits(bits) | (1 << (bits - 1)) | 1)
        if is_prime(candidate):
            return candidate

def test_montgomery():
    print("[1/2] Testing CIOS Montgomery Multiplier (1024-bit)...", end=" ")
    s = 32  # 32 words x 32 bits = 1024 bits
    bit_len = s * W
    n = random.getrandbits(bit_len) | 1
    a = random.getrandbits(bit_len) % n
    b = random.getrandbits(bit_len) % n

    r = 1 << bit_len
    r_inv = pow(r, -1, n)
    expected = (a * b * r_inv) % n

    a_w = int_to_words(a, s)
    b_w = int_to_words(b, s)
    n_w = int_to_words(n, s)
    n_prime = calc_n_prime(n_w[0])

    res_w = montgomery_mult(a_w, b_w, n_w, n_prime, s)
    res = words_to_int(res_w)

    assert res == expected, f"Mismatch: got {hex(res)}, expected {hex(expected)}"
    print("PASS")

def test_rsa_crt():
    print("[2/2] Testing RSA-CRT Signature (512-bit / s=8)...", end=" ")
    s = 8  # 8 words x 32 bits = 256-bit primes -> 512-bit RSA
    prime_bits = s * W

    p = generate_prime(prime_bits)
    q = generate_prime(prime_bits)
    while p == q:
        q = generate_prime(prime_bits)

    n = p * q
    phi = (p - 1) * (q - 1)
    e = 65537
    d = pow(e, -1, phi)

    dp = d % (p - 1)
    dq = d % (q - 1)
    qinv = pow(q, -1, p)

    msg = random.getrandbits(prime_bits * 2 - 8) % n
    expected_sig = pow(msg, d, n)

    sig = rsa_crt_sign(msg, p, q, dp, dq, qinv, s)
    assert sig == expected_sig, "Signature mismatch"

    # Verify signature with public key
    assert pow(sig, e, n) == msg, "Public key verification failed"
    print("PASS")

if __name__ == "__main__":
    print("Running model verification tests...")
    test_montgomery()
    test_rsa_crt()
    print("All tests completed successfully.")
