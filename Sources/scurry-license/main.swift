import Foundation
import ScurryCore

// Used by scripts/setup-owner.sh. The private key stays in ~/.scurry-keys and is never printed.
let vault = OwnerVault()
do {
    switch CommandLine.arguments.dropFirst().first {
    case "keygen": try vault.createKey()
    case "public-key": print(try vault.publicKey())
    default: print("Usage: scurry-license keygen | public-key")
    }
} catch {
    FileHandle.standardError.write(Data("Error: \(error.localizedDescription)\n".utf8)); exit(1)
}
