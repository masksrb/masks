# The browser run

`./dev browser [image]` boots a masks from an image and opens its real pages in Chromium. It sets up
the first manager with a password and an authenticator app, signs them out and in, opens each screen
of the console, adds an app, and invites a person. That person adds a passkey through Chromium's
virtual authenticator, signs in with it, and answers an app's request for consent.

The first run downloads Chromium.

Options:

- `--update` records the outlines again.
- `--headed` shows the browser.
- `--keep` leaves the stack running afterwards.

## What each screen is checked for

The last test looks at every screen the run opened.

- **Its outline.** `outlines/` holds one text file per screen: the roles, names, and text a screen
  reader gets, or the headings alone for a console screen. Fonts and antialiasing differ between
  computers, so pixels are never compared. Keys, codes, ports, and the name of the operating system
  are replaced before the comparison.
- **Its accessibility.** axe-core runs with every default rule on each screen in the light theme, in
  the dark theme, and at the size of a phone. One violation fails the run.

When you change what a screen says, run `./dev browser --update` and commit the new outline.

## Screenshots

Each run writes three pictures of each screen to `screenshots/`. CI keeps them as the
`browser-screenshots` artifact of the `browser` job, so you can compare the pictures of two runs by
eye. When a test fails, `results/` holds a Playwright trace, and CI keeps it as `browser-results`.

The stack keeps its data in memory. Nothing is left when the run ends.
