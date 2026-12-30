# BurgerBooth

An iPhone camera (iOS 13 or later) that shows where to put things, tells you when to shoot, and adds a soft hazy glow.

## 1. Build it on GitHub

1. Unzip this project on your PC and open the HazeCam folder.
2. On github.com, make a new repository named HazeCam.
3. Choose "uploading an existing file", then drag in everything inside the HazeCam folder, including `.github`. Commit.
4. Open the Actions tab and wait for a green tick.
5. Open that run and download `BurgerBooth-ipa`. Unzip it to get `BurgerBooth.ipa`.

If you see a red cross, open the Compile step and copy the error text. If nothing runs, `.github/workflows/build.yml` did not upload.

## 2. Install it from Windows

1. Install iTunes from Apple's website, not the Microsoft Store, then install Sideloadly from sideloadly.io.
2. Plug in the iPhone and tap Trust.
3. Drag `BurgerBooth.ipa` into Sideloadly, enter your Apple ID and press Start.
4. On the iPhone: Settings > General > VPN & Device Management > your Apple ID > Trust.

With a free Apple ID, repeat step 3 every 7 days.

## 3. Open it when you tap Camera

1. Shortcuts > Automation > Create Personal Automation > App.
2. Choose Camera, keep "Is Opened" ticked, tap Next.
3. Add the action Open App and choose BurgerBooth. Tap Next.
4. Turn off Ask Before Running.

Turn this automation off when you want the normal Camera.
