# IANUS

**Masks your sensitive data on your Mac, before it reaches ChatGPT, Claude or any other AI.**

You type a prompt with a supplier name, a raw material code or a formulation. IANUS replaces them with
placeholders right in the chat box, before you press Send. The AI still understands the question. It
just never sees the secret.

![IANUS in ChatGPT: a resin grade becomes a description before Send](docs/demo.gif)

*Typing a resin grade in ChatGPT: at level 3 IANUS replaces it with a description, so the AI knows what kind of resin it is, but not which product.*

```
You type:   BASF will supply Tinuvin 292 for the new primer by Friday.
Level 2:    [COMPANY_1] will supply [RAW_MATERIAL_1] for the new primer by Friday.
Level 3:    [chemical producer (diversified) #1] will supply [HALS light stabilizer (liquid) #1] for the new primer by Friday.
```

## What it does

- **Works where you type.** IANUS watches the text field of AI apps and websites and masks words as you
  type, so protected words reach the chat already masked. No copy and paste, no extra steps.
- **Your dictionary.** Companies, raw materials, internal codes and projects you add are always masked.
- **Built for chemistry.** Optional built-in library of brands, product grades and chemical companies.
  Products are masked when written with their grade code ("Acronal 290 D", "Desmodur N 3390").
  Generic chemical names (xylene, TiO2) stay visible.
- **Three levels.** 1 = warn only, 2 = placeholders (`[COMPANY_1]`), 3 = descriptions
  (`[epoxy resin #1]`), so the AI still knows what kind of material it is.
- **Restores the answer.** Placeholders in the AI's reply can be turned back into your real names, on
  your Mac only.
- **Files too.** Masks Word, Excel, PDF and text files before you upload them.

## Privacy by design

- Everything runs on your Mac. No network code, no cloud, no account.
- Messages are never saved. The placeholder table and your dictionaries are encrypted
  (AES-256, key in the Keychain) and excluded from backups.
- IANUS only acts in the apps and websites you choose (AI apps by default). Banking apps, password
  managers, Keychain, Wallet and every password field are always ignored.
- IANUS windows are hidden from screen recording.

## Build and run

Requirements: macOS 14 or later, Xcode 15 or later.

1. Open `Ianus.xcodeproj`.
2. Select the **Ianus** target → **Signing & Capabilities** → choose your own **Team**.
3. Press **Run**.
4. When asked, turn on **IANUS** in System Settings → Privacy & Security → Accessibility.
   IANUS needs it to read and mask the text field you are typing in.

## Test cases

`benchmark/` contains 100 test cases (50 for the Mac engine). In the app: IANUS menu →
**Run benchmark (test cases)…**. To change them, edit `benchmark/fai_casi.py` and regenerate.

## Status

IANUS is a **prototype**. It works, but expect rough edges: test it on your own text before relying on
it, and report what it misses.

All company names, products, people and quantities in examples and tests are fictional or used for
demonstration only.

## Code language

Code comments and identifiers are in Italian (e.g. `Controllore` = checker, `maschera` = mask,
`segnaposto` = placeholder). The app interface is in English.

## License

MIT, see [LICENSE](LICENSE).
