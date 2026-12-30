import type { Html } from "effect/ui/html";
import { REPO_URL } from "./data";
import { ShieldIcon } from "./icons";
import { styles, sx } from "./sx";

interface PermissionRow {
  readonly permission: string;
  readonly purpose: string;
}

const PERMISSION_ROWS: ReadonlyArray<PermissionRow> = [
  {
    permission: "Content scripts (GitHub & curated Mac app domains)",
    purpose:
      "Runs automatically only on GitHub repositories and curated macOS app landing pages to read the page URL, title, and visible anchor links locally and display the optional install card.",
  },
  {
    permission: "activeTab & scripting",
    purpose:
      "When you click the extension toolbar icon on any other website, scans the active tab on demand for macOS .dmg or GitHub release links and opens nix-app-store:// links when you click Install or Search.",
  },
  {
    permission: "storage",
    purpose:
      "Saves your preferences locally on your device using chrome.storage.local (whether the automatic popup is enabled, which sites you muted, and a short-lived cache of public GitHub release metadata).",
  },
  {
    permission: "https://api.github.com/*",
    purpose:
      "Sends unauthenticated read-only requests to GitHub's public latest-release API only when inspecting a GitHub repository page, to check whether it publishes a prebuilt macOS .dmg or .zip release asset.",
  },
];

export function renderPrivacyPage<M>(h: Html.H<M>) {
  return h.main.children(
    h.section.class(sx(styles.pageHero)).children(
      h.span.class(sx(styles.pageEyebrow)).children(
        ShieldIcon(h, 14),
        "Chrome Extension Privacy Policy",
      ),
      h.h1.class(sx(styles.pageTitle)).children("Privacy Policy"),
      h.p
        .class(sx(styles.pageIntro))
        .children(
          "The Nix App Store Chrome Extension runs locally in your browser, collects no personal data, and includes no analytics, tracking, or advertising.",
        ),
    ),

    h.article.class(sx(styles.docContainer)).children(
      h.section.id("summary").class(sx(styles.docSection)).children(
        h.h2.class(sx(styles.docH2)).children("1. Summary"),
        h.p
          .class(sx(styles.docParagraph))
          .children(
            "Effective date: December 30, 2026. This Privacy Policy applies to the Nix App Store browser extension for Google Chrome and Chromium-based browsers.",
          ),
        h.p
          .class(sx(styles.docParagraph))
          .children(
            "The extension has a single purpose: detecting when you are viewing a macOS application landing page or GitHub repository and offering a one-click ",
            h.code.class(sx(styles.inlineCode)).children("nix-app-store://"),
            " link to install that app with the local Nix App Store macOS application. We do not operate any backend servers for the extension, and we do not collect, log, sell, or share your browsing history or personal information.",
          ),
      ),

      h.section.id("data-handling").class(sx(styles.docSection)).children(
        h.h2.class(sx(styles.docH2)).children("2. What Data the Extension Accesses"),
        h.p
          .class(sx(styles.docParagraph))
          .children(
            "All page inspection happens locally inside your browser and stays on your device:",
          ),
        h.ol.class(sx(styles.docOrderedList)).children(
          h.li.children(
            h.strong("Local page detection: "),
            "On curated macOS app domains and GitHub repositories (or on any other site only when you explicitly click the extension toolbar icon), the extension inspects the page URL, document title, and up to 400 ",
            h.code.class(sx(styles.inlineCode)).children("<a href>"),
            " links against an offline bundled macOS app catalog and filename heuristics (such as ",
            h.code.class(sx(styles.inlineCode)).children(".dmg"),
            " links or ",
            h.code.class(sx(styles.inlineCode)).children("flake.nix"),
            "). Form inputs, cookies, passwords, authentication tokens, and full page content are never read or stored.",
          ),
          h.li.children(
            h.strong("Local browser storage: "),
            "The extension stores only three small items in ",
            h.code.class(sx(styles.inlineCode)).children("browser.storage.local"),
            ": your auto-popup toggle (",
            h.code.class(sx(styles.inlineCode)).children("nix_app_store_auto_popup"),
            "), the list of hostnames or repositories you muted (",
            h.code.class(sx(styles.inlineCode)).children("nix_app_store_muted_hosts"),
            "), and a temporary cache of public GitHub release metadata (",
            h.code.class(sx(styles.inlineCode)).children("nix_app_store_github_cache"),
            ", capped at 100 entries and expiring after 10 to 30 minutes). Per-tab detection state is kept only in memory and cleared when a tab closes.",
          ),
          h.li.children(
            h.strong("Local app handoff: "),
            "When you explicitly click an Install or Search button, the extension opens a ",
            h.code.class(sx(styles.inlineCode)).children("nix-app-store://"),
            " protocol URL handled directly by the Nix App Store desktop app on your Mac. No remote Nix App Store server receives this action.",
          ),
        ),
      ),

      h.section.id("network-requests").class(sx(styles.docSection)).children(
        h.h2.class(sx(styles.docH2)).children("3. External Network Requests"),
        h.p
          .class(sx(styles.docParagraph))
          .children(
            "The extension contains no telemetry, analytics SDKs, crash reporters, or third-party trackers. The only external network request the extension ever makes is an unauthenticated read-only request to ",
            h.code
              .class(sx(styles.inlineCode))
              .children("https://api.github.com/repos/{owner}/{repo}/releases/latest"),
            " when you visit a GitHub repository page (",
            h.code.class(sx(styles.inlineCode)).children("github.com/{owner}/{repo}"),
            "). This request checks whether the repository publishes a macOS release asset, includes no user identifiers or cookies, and is sent directly from your browser to GitHub subject to GitHub's Privacy Statement.",
          ),
      ),

      h.section.id("permissions").class(sx(styles.docSection)).children(
        h.h2.class(sx(styles.docH2)).children("4. Browser Permissions Used"),
        h.div.class(sx(styles.tableWrap)).children(
          h.table.class(sx(styles.specTable)).children(
            h.thead.children(
              h.tr.children(
                h.th.class(sx(styles.specTh)).children("Permission"),
                h.th.class(sx(styles.specTh)).children("Why It Is Needed"),
              ),
            ),
            h.tbody.children(
              ...PERMISSION_ROWS.map((row) =>
                h.tr.children(
                  h.td.class(sx(styles.specTd)).children(
                    h.code.class(sx(styles.inlineCode)).children(row.permission),
                  ),
                  h.td.class(sx(styles.specTd)).children(row.purpose),
                ),
              ),
            ),
          ),
        ),
      ),

      h.section.id("limited-use").class(sx(styles.docSection)).children(
        h.h2
          .class(sx(styles.docH2))
          .children("5. Data Sharing, Retention & Chrome Web Store Limited Use"),
        h.p
          .class(sx(styles.docParagraph))
          .children(
            "We do not collect, sell, rent, trade, or transfer user data to any third party. The extension's use of information received from browser APIs adheres strictly to the Chrome Web Store User Data Policy, including the Limited Use requirements.",
          ),
        h.p
          .class(sx(styles.docParagraph))
          .children(
            "Because all extension settings and cache entries live exclusively in your browser's local storage, you can remove muted sites at any time from the toolbar popup or delete all stored data by uninstalling the extension.",
          ),
      ),

      h.section.id("contact").class(sx(styles.docSection)).children(
        h.h2.class(sx(styles.docH2)).children("6. Open Source & Contact"),
        h.p
          .class(sx(styles.docParagraph))
          .children(
            "The Nix App Store Chrome Extension is fully open source so you can inspect every permission and network call directly in ",
            h.a
              .class(sx(styles.link, styles.inlineLink))
              .attrs({
                href: `${REPO_URL}/tree/main/extension`,
                target: "_blank",
                rel: "noopener noreferrer",
              })
              .children("github.com/osbyrne/nix-app-store/tree/main/extension"),
            ".",
          ),
        h.p
          .class(sx(styles.docParagraph))
          .children(
            "If you have questions about this Privacy Policy, please open an issue at ",
            h.a
              .class(sx(styles.link, styles.inlineLink))
              .attrs({
                href: `${REPO_URL}/issues`,
                target: "_blank",
                rel: "noopener noreferrer",
              })
              .children("github.com/osbyrne/nix-app-store/issues"),
            " or reach out to ",
            h.a
              .class(sx(styles.link, styles.inlineLink))
              .attrs({
                href: "https://x.com/osbyrneagain",
                target: "_blank",
                rel: "noopener noreferrer",
              })
              .children("@osbyrneagain"),
            ". Material updates to this policy will be published at this URL with an updated effective date.",
          ),
      ),
    ),
  );
}
