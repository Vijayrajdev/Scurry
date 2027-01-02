cask "scurry" do
  version "3.0.0"
  sha256 "264ddbb0809636b2bc35820ec4063f58fa2cbfd4b419e074b61a8a0666cbf2b3"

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
