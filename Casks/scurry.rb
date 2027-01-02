cask "scurry" do
  version "4.0.0"
  sha256 "eafc195467affb92fc92c9eb0bb20fd9ad0a60193c313860bbcb18c59d73b1b4"

  url "https://github.com/Vijayrajdev/Scurry/releases/download/v#{version}/Scurry.zip"
  name "Scurry"
  desc "Smooth scrolling, monitor controls and keyboard changes"
  homepage "https://vijayrajdev.github.io/Scurry/"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "Scurry.app"

  uninstall quit:       "com.vijayrajdev.scurry",
            login_item: "Scurry"

  zap trash: [
    "~/Library/Application Support/Scurry",
    "~/Library/Preferences/com.vijayrajdev.scurry.plist",
  ]

  caveats <<~EOS
    Apple hasn't checked Scurry, so macOS warns you the first time you open each version.
    Click Done, then go to System Settings > Privacy & Security and click Open Anyway.
  EOS
end
