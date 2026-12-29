# Google Play Console answers

Copy-paste text for Play Console. Update this file when the app's data handling changes.

## Store listing

**App name** (max 30)

```text
Hindsight: Chess Game Review
```

**Short description** (max 80)

```text
See where your chess game turned: every move rated, key mistakes explained.
```

**Full description** (max 4000)

```text
See where your chess game turned.

Hindsight reviews your games move by move. It rates every move, explains the mistakes and shows the better move on the board, so you finish each review knowing the moments that decided the game.

START IN SECONDS
• Enter a Chess.com or Lichess username and pick a recent game
• Paste a game link
• Paste a PGN, or share one from another app
• No account needed

WHAT YOU GET
• A verdict on every move, from Brilliant and Great to Mistake, Miss and Blunder
• Accuracy for both players, plus a breakdown of the opening, middlegame and endgame
• An estimated rating for how each side played in that game
• An evaluation graph that shows where the game swung
• Coach notes on key moves, in plain words
• The engine's best move and follow-up line on the board

LEARN FROM YOUR MISTAKES
• Retry a mistake and look for the better move yourself
• Play your own moves from any position to test an idea
• Open a player page to see accuracy game by game and common mistakes

STRONG ANALYSIS ON YOUR PHONE
Stockfish runs on your device. Choose quick, standard or deep analysis.

GOOD TO KNOW
• Hindsight is free, with no ads. You can run up to 60 new reviews a day.
• An internet connection is needed to load games and create reviews.
• Reviews are shared: once a game is reviewed, anyone can open that review. Don't put private information in a PGN.
• Coach notes are AI-generated and can be wrong. You can report a note, a game or a player from the review menu.

Hindsight is open source under the GPLv3. It is an independent project, not affiliated with or endorsed by Chess.com or Lichess.
```

**Other fields**

| Field | Value |
|---|---|
| App or game | App |
| Category | Education |
| Price | Free |
| Contact email | privacy@almadih.dev |
| Website | https://hindsight.almadih.dev |
| Privacy policy | https://hindsight.almadih.dev/privacy |
| App icon | `mobile/assets/brand/play-store-512.png` |
| Feature graphic (1024 x 500) | `promo/store/out/feature.png` (local, not in git) |
| Phone screenshots, in order | `promo/store/out/01.png` to `07.png` (local, not in git) |

**Release notes for 1.3.0** (1.3.0+17, max 500)

```text
• Drag pieces to set up a position, or drag them off the board to remove them.
• Copy or share the FEN of a position.
• Search your position history by move, label or FEN.
• Tap an accuracy icon in the review summary to see the percentage for that stage.
• Position analysis now follows your analysis quality setting.
• More reliable push notifications and update checks.
```

**Release notes for 1.2.0** (max 500)

```text
• New: Analyze position. Set up a board or paste a FEN, play from it, and see a verdict for each move, the best move and the evaluation.
• Your last 100 analyzed positions are saved on your device.
• Touch a piece on the board to see its legal moves.
• Tap a move count in the summary to jump to the first of those moves.
• Fixed links to the original game for Chess.com.
```

## Data safety

| Question | Answer |
|---|---|
| Does your app collect or share any of the required user data types? | Yes |
| Is all of the user data collected by your app encrypted in transit? | Yes (HTTPS) |
| Which methods of account creation does your app support? | My app does not allow users to create an account |
| Do you provide a way for users to request that their data is deleted? | Yes, by email to privacy@almadih.dev |

Select these four data types and leave the rest unselected. For all four: **Collected**: yes. **Shared**: no. **Processed ephemerally**: no. **Required**: users can't turn it off.

| Data type | Purposes | What it is |
|---|---|---|
| Personal info > User IDs | App functionality | Chess usernames, looked up and stored with reviews |
| App activity > Other user-generated content | App functionality | Games (PGN) sent for review, stored with the review |
| App activity > App interactions | Analytics | Daily active count, sent when the app opens |
| Device or other IDs | App functionality; Analytics; Developer communications; Fraud prevention, security, and compliance | Shorebird's random install ID; hashed IP for the active count; Firebase installation ID for announcements; IP address for rate limits |

Why "Shared" is no:

- Cloudflare, Firebase and Shorebird process data for us, which Google counts as service providers.
- Usernames go to Chess.com or Lichess only when the user looks one up.
- Reviews are public because the user chose to review that game, and the app says reviews are shared.
- Reports stay in D1 only, unless the operator sets the optional `REPORT_WEBHOOK_URL` moderation alert secret. Then each report's text, game hash, move number and review link (no IP) are also forwarded to that endpoint.

Why **Approximate location** is not selected: Google requires it only when location is inferred from the IP address, and we never do that.

## App content

| Section | Answer |
|---|---|
| Ads | No ads |
| App access | All functionality is available without special access |
| Target audience | 13-15, 16-17, 18 and over. Not designed for children |
| Advertising ID | Not used |
| News, health, financial features, government app | No to all |

**Content rating questionnaire:** choose the category for utility, productivity or other apps. Answer no to violence, sexual content, language, drugs, gambling, purchases and location sharing. Users can't message each other. Answer yes to:

- Users can share content with others: reviews are public.
- Users can block and report other users or their content (from 1.1.4): both are in the review menu.
- Online content: coach notes are AI-generated.
- News or educational product: Google counts apps that teach.

**Reports:** check them often, because Google expects timely action: `python3 api/scripts/moderate.py list`. Optionally set the `REPORT_WEBHOOK_URL` Cloudflare Worker secret (`wrangler secret put REPORT_WEBHOOK_URL`) to receive fail-open alert notifications when a new report is submitted (no reporter IP is sent).

**Note to the reviewer**

```text
No login is needed. Tap "Try a demo review" on the home screen for a full review straight away. To review a real game, choose Lichess or Chess.com, enter any public username and pick a game. Coach notes are AI-generated; to report one, open a review, open the menu and tap "Report AI coach note". The same menu has "Report game or player" and "Block player". Before the first review, the app asks the user to accept the terms.
```
