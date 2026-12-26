import { A, ArticleShell, H2, P, SECTION } from "@/components/ArticleShell";
import { CONTACT_EMAIL, pageMeta, REPO_URL } from "@/lib/site";

const PATH = "/privacy";
const TITLE = "Privacy Policy";
const DESCRIPTION = "What data Hindsight Chess collects, how reviews are cached and shared, which third-party services are used, and how to contact us.";

export const metadata = pageMeta(PATH, TITLE, DESCRIPTION);

export default function PrivacyPolicy() {
  return (
    <ArticleShell type="WebPage" path={PATH} title={TITLE} description={DESCRIPTION} modified="2026-12-26" updated="December 26, 2026">
      <section className={SECTION}>
        <h2 className={H2}>Overview</h2>
        <p className={P}>
          Hindsight Chess is a free, account-free chess game review tool available on the web and Android. We do not require registration, do not sell personal
          data, and do not show third-party ads.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Data we collect and store</h2>
        <p className={P}>
          <strong>Chess games and reviews (publicly shared):</strong> When you analyze a game, the PGN, player usernames, ratings, and generated review are
          stored in our database (Cloudflare D1) under a deterministic hash of the game. Once a game is reviewed, anyone with the review link or who looks up
          that game or player can view the cached review. If you use &ldquo;Re-analyze privately&rdquo;, your analysis is returned only to you and is not saved.
          Stored reviews are kept until you ask us to remove them.
        </p>
        <p className={P}>
          <strong>IP addresses (rate limiting &amp; abuse prevention):</strong> When you request a new game analysis or submit a report, we store
          your IP address temporarily in Cloudflare D1 to enforce per-connection rate limits (5 new analyses per minute, 60 per day; 10 reports per day). IP
          addresses older than 24 hours are erased the next time anyone runs a new analysis.
        </p>
        <p className={P}>
          <strong>Reports:</strong> If you report a coach note, game or player in the app, we store the game hash, move number (ply), your selected reason, and
          the timestamp so we can review it, remove content that breaks our terms and improve coach quality. If the operator configures an optional moderation
          alert webhook, the submitted report text and the review link (never your IP) are forwarded to it.
        </p>
        <p className={P}>
          <strong>On-device preferences:</strong> Recent usernames you look up (up to 5), your last chosen platform, engine depth, sound setting, blocked players, whether you accepted the terms, and the last 100 positions you analyze are stored
          locally on your device (<code className="text-fg">localStorage</code> on the web, <code className="text-fg">SharedPreferences</code> on Android). We never receive these lists, and positions stay in your browser unless you open a shared position link (whose FEN is included in the URL sent to our server and <code className="text-fg">stats.almadih.dev</code>); when you look up a username, that username and its platform are sent to our server to find its games. On Android, if you have Google backup on, it may include this on-device data.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Third-party services</h2>
        <p className={P}>
          <strong>Cloudflare:</strong> Hosts the web app, API (Workers), cache (KV), database (D1), and Workers AI (Z.ai&rsquo;s GLM-5.3 model), which receives move
          summaries, sanitized player names and ratings to generate short coach comments.
        </p>
        <p className={P}>
          <strong>Chess.com &amp; Lichess:</strong> When you look up a username or paste a game link, our server fetches publicly available game data from
          Chess.com&rsquo;s Published-Data API or Lichess&rsquo;s public API and caches game lists briefly (5 minutes for lists, 1 hour for single-game links).
        </p>
        <p className={P}>
          <strong>Analytics:</strong> The Android app contains <strong>no</strong> analytics, tracking, or advertising SDKs. The website uses a lightweight,
          self-hosted, cookieless page-view counter (<code className="text-fg">stats.almadih.dev</code>).
        </p>
        <p className={P}>
          <strong>Active-user count (Android app):</strong> When the app checks for updates, our server counts it toward an anonymous daily total of active
          devices, with the app version and platform. It stores a one-way hash of your IP address mixed with a secret and the date, never the IP itself; the
          hash changes every day, so your visits can&rsquo;t be linked across days.
        </p>
        <p className={P}>
          <strong>Firebase Cloud Messaging (Google):</strong> Used on Android only to deliver broadcast announcements, and only if you allow
          notifications. It uses an anonymous FCM registration token, created once you allow them, with no user accounts and no advertising.
        </p>
        <p className={P}>
          <strong>Shorebird:</strong> Used on Android to check for and download small over-the-air code bugfixes without requiring a full app store reinstall.
          Each check sends the app version, platform, processor type and a random install ID, which Shorebird uses to count installs and roll out fixes. The ID
          isn&rsquo;t derived from your device or linked to you, and it is reset when you uninstall the app or clear its data.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Children&rsquo;s privacy</h2>
        <p className={P}>
          Hindsight is intended for a general audience aged 13 and older. We do not knowingly collect personal information from children under 13.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Removal requests &amp; contact</h2>
        <p className={P}>
          Because Hindsight has no user accounts, there is no account to delete. You can clear locally stored usernames and settings at any time by clearing
          your browser data or Android app storage. If you would like a cached review removed or have privacy questions, email{" "}
          <a href={`mailto:${CONTACT_EMAIL}`} className={A}>
            {CONTACT_EMAIL}
          </a>
          . The full source code is available on{" "}
          <a href={REPO_URL} className={A}>
            GitHub
          </a>
          .
        </p>
      </section>
    </ArticleShell>
  );
}
