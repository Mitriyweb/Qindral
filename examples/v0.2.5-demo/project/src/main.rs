fn main() {
    let _key = Rsa::generate(2048);
    let _sig = Ecdsa::sign(&key, message);
    let _cipher = Aes128::new(key);
    let _kem = MlKem::generate_keypair();
    let _dsa = MlDsa::sign(&key, message);
    let _hash_sig = SlhDsa::sign(&key, message);
    let _hybrid = "X25519MLKEM768";
}
