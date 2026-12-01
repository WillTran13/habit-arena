# Releasing Habit Arena

How to make the app download for a GitHub release. Run every step on the Mac, from the repo root.

## 1. Check

1. Work on `main`, with a clean `git status`.
2. Run every check: `cd apple && ./build.sh verify && cd ..`
3. Seal anything you opened. The build copies the whole `content/` folder into the app, so an open copy would ship too. Sealing deletes the open copy.

   ```bash
   ls content/_open                       # nothing should be listed
   python3 tools/content.py seal world    # for each file that is listed
   ```

4. Set the version in `apple/project.yml`: `MARKETING_VERSION` (for example `2.0.0`), and raise `CURRENT_PROJECT_VERSION` by 1.

## 2. Build

```bash
cd apple
./build.sh release     # makes apple/build-output/Release/HabitArena.app
```

## 3. Package

The zip holds the app and the licenses of the open-source packages built into it. Their MIT licenses ask for this notice in every copy. Do not add files inside `HabitArena.app` after the build: that breaks its signature.

```bash
cd build-output
VERSION=2.0.0
mkdir "HabitArena-$VERSION"
ditto Release/HabitArena.app "HabitArena-$VERSION/HabitArena.app"
{ echo "Habit Arena $VERSION includes these open-source packages."
  for d in DerivedData-Release/SourcePackages/checkouts/*/; do
    f=$(ls "$d" | grep -i -m1 -E '^(licen[cs]e|copying)')
    [ -n "$f" ] && { printf '\n== %s ==\n\n' "$(basename "$d")"; cat "$d/$f"; }
  done; } > "HabitArena-$VERSION/THIRD-PARTY-NOTICES.txt"
ditto -c -k --sequesterRsrc --keepParent "HabitArena-$VERSION" "HabitArena-$VERSION-macOS.zip"
shasum -a 256 "HabitArena-$VERSION-macOS.zip"
```

## 4. Try it like a new user

1. Make a second user account on the Mac (System Settings, Users & Groups), or ask a friend.
2. Download the zip there (AirDrop works), open it, and move the app to Applications.
3. Open the app. macOS blocks it. Allow it in System Settings, Privacy & Security, with **Open Anyway**.
4. Check that the app starts empty, that you can create a Champion, and that a match saves.

## 5. Publish

On github.com: **Releases**, then **Draft a new release**. Make the tag `v2.0.0`, attach the zip, paste the notes below, and publish. Or, with the GitHub CLI:

```bash
gh release create "v$VERSION" "HabitArena-$VERSION-macOS.zip" --title "Habit Arena $VERSION" --notes-file notes.md
```

Release notes to start from:

```markdown
## What's new
- (the main changes, from DOCUMENTATION.md)

## Install
Needs macOS 26 or newer on Apple silicon. Unzip, move Habit Arena to Applications, and open it.
The first time, allow it in System Settings → Privacy & Security → Open Anyway.
Full steps: https://github.com/WillTran13/habit-arena#download

SHA-256 of the zip: (the shasum line from step 3)
```

## Good to know

- GitHub does not limit the bandwidth of release downloads. Git LFS downloads (cloning the art and music) do count against the account's monthly LFS quota.
- Keep "Include Git LFS objects in archives" off in the repo settings. Then the "Source code" zips on the release page leave out the art and music, and use no LFS quota. People who build from source clone with Git LFS instead.
