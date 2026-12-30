# Lens Lyrics

Song lyrics on Meta Ray-Ban Display glasses, in time with whatever Spotify is playing. Just the words.

Free and open source, for personal use. You set up your own copy, and you don't need to know any code.

**You need:** Meta Ray-Ban Display glasses, a Mac with macOS 13 or later, the Spotify desktop app and a free [GitHub account](https://github.com/signup).

## Set it up

### 1. Make your own copy

At the top of this page, click **Use this template**, then **Create a new repository**. Name it `lens-lyrics`, keep it **Public** and click **Create repository**.

![Click Use this template, then Create a new repository](guide/1-make-a-copy.gif)

### 2. Turn on your page

In your new copy, click **Settings** (it may be under **More**), then **Pages**. Under **Branch**, choose **main**, change **/ (root)** to **/docs** and click **Save**.

Wait a few minutes and refresh. Your page address appears at the top. Copy it.

![Click Settings, then Pages, choose main and docs, then Save](guide/2-turn-on-your-page.gif)

### 3. Get the Mac app

Download **Lens-Lyrics.zip** from [Releases](https://github.com/arminsheibani/lens-lyrics/releases/latest), open it, and drag **Lens Lyrics** to your Applications folder.

![Download the app from Releases](guide/3-get-the-app.gif)

### 4. Paste your page address

Open Lens Lyrics, paste the address from step 2 and click **Continue**.

![Paste your page address and click Continue](guide/4-paste-address.gif)

### 5. Link your glasses

Look at the code on your Mac with your glasses on, and confirm. If they don't read it, click **Copy Link** and add it as a web app in the Meta AI app.

![Look at the code, or click Copy Link](guide/5-link-glasses.gif)

Now play a song in Spotify. If macOS asks to let Lens Lyrics control Spotify, allow it. It only reads the song and position.

## On the glasses

| Swipe | What it does |
| --- | --- |
| Left or right | Moves the words later or earlier |
| Up or down | Makes the text bigger or smaller |

## If something isn't working

- **No words:** your Mac must be awake, with Spotify and Lens Lyrics both open. Lens Lyrics is the speech bubble in the menu bar.
- **"Lens Lyrics isn't at that address yet":** GitHub can take a few minutes to turn your page on. Check step 2, then try again.
- **"No timed lyrics found":** nobody has added that song to the lyrics database yet.
- **Words are early or late:** swipe left or right.

## How it works

The Mac app sees what Spotify is playing and sends a small encrypted message through [ntfy.sh](https://ntfy.sh). Your page on the glasses reads it with your private code and gets the timed words from [LRCLIB](https://lrclib.net). There's no account, no tracking and no server of ours.

Keep your link private. Anyone who has it can see what you're playing.

To build the Mac app yourself, install Xcode and run `mac/build.sh`. `docs` is the glasses page, `test` checks the whole chain, and `clips` makes the pictures above.

## Lyrics and rights

The code is free under the [MIT licence](LICENSE). The lyrics are not part of it: no lyrics are stored here, and they belong to their songwriters and publishers. LRCLIB is a community database, not a licence. You're responsible for how you use it, so keep it personal.

Lens Lyrics is not made, approved or supported by Spotify, Meta or LRCLIB.

Made by [Archii](https://archii.co.uk) in Hove.
