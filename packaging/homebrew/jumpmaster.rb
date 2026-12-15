# Homebrew cask for Jumpmaster. The release workflow fills `version` and
# `sha256` (scripts/ci/fill_cask.py) and attaches the result to the release;
# that file goes to Casks/jumpmaster.rb in moabbas7/homebrew-jumpmaster.
#   brew install --cask moabbas7/jumpmaster/jumpmaster
cask "jumpmaster" do
  version "0.0.0"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"

  url "https://github.com/moabbas7/jumpmaster/releases/download/v#{version}/Jumpmaster-macOS.dmg"
  name "Jumpmaster"
  desc "Open-source voice and screen computer-use agent that works with any model"
  homepage "https://moabbas7.github.io/jumpmaster/"

  depends_on macos: ">= :sonoma"
  depends_on arch: :arm64

  app "Jumpmaster.app"

  # The app is not notarized: without this macOS refuses the first open.
  postflight do
    system_command "/usr/bin/xattr",
                   args: ["-dr", "com.apple.quarantine", "#{appdir}/Jumpmaster.app"],
                   sudo: false
  end

  uninstall quit: "io.github.moabbas7.jumpmaster"

  zap trash: [
    "~/.jumpmaster",
    "~/Library/Application Support/Jumpmaster",
    "~/Library/Logs/Jumpmaster",
    "~/Library/Preferences/io.github.moabbas7.jumpmaster.plist",
  ]
end
