cask "thinglet" do
  version "1.0"
  sha256 "32f51b529d41d69497c2d164ad12300cc8e5eb29f974fd3265fb91ca72e46a14"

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
