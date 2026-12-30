# Lens Lyrics

Song lyrics on Meta Ray-Ban Display glasses, in time with whatever Spotify is playing. Just the words.

Free and open source, for personal use. No account needed.

**You need:** Meta Ray-Ban Display glasses, a Mac with macOS 13 or later and the Spotify desktop app.

## Set it up

1. Download **Lens-Lyrics.zip** from [Releases](https://github.com/arminsheibani/lens-lyrics/releases/latest), open it and drag **Lens Lyrics** to your Applications folder.
2. Open it, look at the code with your glasses on, and confirm.
3. Play a song. If macOS asks to let Lens Lyrics control Spotify, allow it. It only reads the song and position.

If your glasses don't read the code, click **Copy Link Instead** and add it as a web app in the Meta AI app.

## On the glasses

| Swipe | What it does |
| --- | --- |
| Left or right | Moves the words later or earlier |
| Up or down | Makes the text bigger or smaller |

## If something isn't working

- **No words:** your Mac must be awake, with Spotify and Lens Lyrics both open. Lens Lyrics is the glasses in the menu bar.
- **"No timed lyrics found":** nobody has added that song to the lyrics database yet.
- **Words are early or late:** swipe left or right.

## How it works

The Mac app sees what Spotify is playing and sends a small encrypted message through [ntfy.sh](https://ntfy.sh). The page on the glasses reads it with your private code and gets the timed words from [LRCLIB](https://lrclib.net). The page is a plain website hosted by us. It never receives your private code or what you're playing, and there's no account or tracking.

Keep your link private. Anyone who has it can see what you're playing.

## Host it yourself

1. Click **Use this template**, name your copy `lens-lyrics` and make it public.
2. In its **Settings > Pages**, choose the **main** branch and the **/docs** folder, then save.
3. In the Mac app's menu, choose **Use Your Own Page…** and enter your GitHub username.

To build the Mac app, install Xcode and run `mac/build.sh`. `docs` is the glasses page and `test` checks the whole chain.

## Lyrics and rights

The code is free under the [MIT licence](LICENSE). The lyrics are not part of it: no lyrics are stored here, and they belong to their songwriters and publishers. LRCLIB is a community database, not a licence. You're responsible for how you use it, so keep it personal.

Lens Lyrics is not made, approved or supported by Meta, Ray-Ban, Spotify or LRCLIB.

Made by [Archii](https://archii.co.uk) in Hove.
