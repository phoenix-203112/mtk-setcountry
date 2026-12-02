# MTK SetCountry — make 6 GHz Wi-Fi visible on MediaTek cards

## What this is

Your router has a 6 GHz network. Your phone can see it. Your Windows PC with a MediaTek Wi-Fi card cannot — the SSID simply never shows up.

Nothing is broken. MediaTek cards decide which country's radio rules to follow by *listening to the Wi-Fi networks around them*. If the surrounding networks say "China", the card applies China's rules — and China has no 6 GHz Wi-Fi allocation, so the card hides 6 GHz entirely.

This tool turns that automatic decision off and pins one fixed country instead (for example US, where 6 GHz is fully available). Set it once and 6 GHz stays visible, across reboots.

## Supported cards

Any MediaTek client card on the **mtkwecx** driver family:

- MT7921 / MT7922 (Wi-Fi 6E)
- MT7925 / MT7927 (Wi-Fi 7)
- AMD rebrands such as RZ616 / RZ717

Windows 10 / 11. End-to-end verified on MT7927; other family members share the same driver settings and mechanism.

## Quick start

1. Keep all files in this repo in **one folder**. If you have MediaTek's `mtkoem.exe`, put it in the same folder — the scripts use it to double-check the result (optional).
2. Double-click **`MTK-SetCountry.bat`** and approve the administrator prompt.
3. Pick a country from the menu — just press **Enter for US**.
4. Wait about 30 seconds. Wi-Fi will disconnect for roughly 15 seconds while the adapter restarts; that is normal.
5. When the window ends with **DONE**, open your Wi-Fi list — the 6 GHz network should be there.

## The three shortcuts

| File | What it does |
|---|---|
| `MTK-SetCountry.bat` | Pin a country (menu, default US) |
| `MTK-CountryStatus.bat` | Show the current state only — changes nothing |
| `MTK-RestoreCountryDefaults.bat` | Undo everything, back to factory behaviour |

Command line, if you prefer:

```powershell
.\MTK-SetCountry.ps1              # interactive menu
.\MTK-SetCountry.ps1 -Country JP  # pin a specific country
.\MTK-SetCountry.ps1 -Status      # read-only status
.\MTK-SetCountry.ps1 -Rollback    # restore factory defaults
```

## Which country should I pick?

- Just want 6 GHz? Pick **US** — widest channel set, matches most routers.
- Best practice: match the country your router's 6 GHz radio is configured for.
- Picking **CN** will *not* give you 6 GHz — mainland China has no 6 GHz Wi-Fi allocation, so there is nothing to unlock.

## Good to know

- **Driver updates reset everything.** After a MediaTek driver update, 6 GHz may vanish again — just run `MTK-SetCountry.bat` once more.
- **No need to run it at every boot.** The setting persists until a driver update resets it.
- **It is safe and reversible.** Before changing anything, the script saves a timestamped backup (`MTK-reg-backup-*.reg`) next to itself, and every run verifies the result value by value. Undo any time with `MTK-RestoreCountryDefaults.bat`.
- **If a run ends with `MISMATCH`**, a value was changed back after the adapter restarted — some vendor-customised drivers do this. Keep the full window output when asking for help.
- Cards whose region is fused at the factory (special-market SKUs) may not respond; the symptom is that the values write fine but the effective country does not follow.

## How it works, briefly

The driver keeps four registry settings per card. One holds the country code; two switch the automatic decision (dynamic decision and roaming re-decision) on and off; a fourth gates MediaTek's runtime table switching. With the automatic decision on, the country value is an *output* the driver keeps rewriting from what it hears around it. This tool switches the decision off and writes the country as a static *input*, then restarts the adapter so the firmware loads that country's channel/power table.

## Regulatory note

6 GHz availability depends on local law. Pinning a country code that does not match your actual location may violate local radio regulations. This tool exists so your own computer can talk to your own router; you are responsible for complying with the rules where you live.

## License

MIT
