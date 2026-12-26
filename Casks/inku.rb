cask "inku" do
  version "0.1.0"
  sha256 "73dbb87d25ddc514da8761dde344a25433b61407fc9e23e9953038823719dcbf"

  url "https://github.com/sadreactonly/inku/releases/download/v#{version}/inku-macos-arm64.zip"
  name "Inku"
  desc "Dart SDK and simulator for building E Ink apps"
  homepage "https://github.com/sadreactonly/inku"

  depends_on arch: :arm64
  depends_on macos: ">= :sonoma"

  artifact "inku", target: "#{HOMEBREW_PREFIX}/share/inku"
  binary "#{HOMEBREW_PREFIX}/share/inku/bin/inku"
end
