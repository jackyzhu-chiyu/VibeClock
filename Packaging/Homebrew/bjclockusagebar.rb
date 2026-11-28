cask "vibeclock" do
  version "1.1.0"
  sha256 :no_check

  url "https://github.com/jackyzhu-chiyu/VibeClock/releases/download/v#{version}/BJClockUsageBar-macOS-arm64.zip"
  name "VibeClock (BJClockUsageBar)"
  desc "Clean-environment dual-timezone clock & concentric AI agent quota monitor"
  homepage "https://github.com/jackyzhu-chiyu/VibeClock"

  depends_on macos: ">= :sonoma"

  app "BJClockUsageBar.app"

  postflight do
    system_command "/usr/bin/xattr", args: ["-cr", "#{appdir}/BJClockUsageBar.app"]
  end

  zap trash: [
    "~/Library/Application Support/BJClockUsageBar",
  ]
end
