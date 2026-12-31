cask "thinglet" do
  version "1.1"
  sha256 "a388ae49761fc787f4485e009005b03e55c7297c6508c4fc64b9011024c665e0"

  url "https://github.com/MJLiiii/Thinglet/releases/download/v#{version}/Thinglet.zip"
  name "Thinglet"
  desc "Menu bar view of the Today list in Things 3"
  homepage "https://mjliiii.github.io/Thinglet/"

  depends_on macos: :sonoma

  app "Thinglet.app"

  uninstall quit: "local.thinglet.Thinglet"

  zap :not_required

  caveats <<~EOS
    Thinglet needs Things 3. It isn't notarized by Apple, so macOS blocks it the
    first time you open each version. To allow it, click Open Anyway in
    System Settings > Privacy & Security.

    If Thinglet can't read your to-dos after you replace an earlier copy, quit it
    and run:
      tccutil reset All local.thinglet.Thinglet
    Open it again, allow it to access data from other apps in Privacy & Security,
    then reopen it.
  EOS
end
