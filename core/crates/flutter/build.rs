fn main() {
    // Cargokit invokes NDK clang directly, so CMake/ndk-build flexible-page
    // options do not reach this cdylib. Apply the Android linker policy here
    // for every build profile, including NDK r27's 4 KiB default.
    // https://developer.android.com/guide/practices/page-sizes
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("android") {
        println!("cargo:rustc-link-arg-cdylib=-Wl,-z,max-page-size=16384");
        println!("cargo:rustc-link-arg-cdylib=-Wl,-z,common-page-size=16384");
    }
}
