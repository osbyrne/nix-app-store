import type { Html } from "effect/ui/html";
import { ArrowRightIcon, PlayIcon } from "./icons";
import type { AppRoute } from "./routes";
import { styles, sx } from "./sx";

export function renderDemoPage<M>(
  h: Html.H<M>,
  onNavigate: (route: AppRoute) => M,
  isPrimaryNavClick: (e: {
    readonly button: number;
    readonly meta: boolean;
    readonly ctrl: boolean;
    readonly shift: boolean;
    readonly alt: boolean;
  }) => boolean,
) {
  return h.main.children(
    h.section.class(sx(styles.pageHero)).children(
      h.h1.class(sx(styles.pageTitle)).children("See Nix App Store in action."),
      h.p
        .class(sx(styles.pageIntro))
        .children(
          "One click from an app's landing page to a declarative Nix install on macOS.",
        ),
    ),

    /* Silent demo video placeholder (ready to replace with <video autoplay muted loop playsinline>) */
    h.section
      .class(sx(styles.demoVideoWrap))
      .attr("aria-label", "Demo video placeholder")
      .children(
        h.div.class(sx(styles.demoVideoBox)).children(
          h.span
            .class(sx(styles.demoVideoPlayBadge))
            .attr("aria-hidden", "true")
            .children(PlayIcon(h, 24)),
          h.p.class(sx(styles.demoVideoTitle)).children("Silent demo video coming soon"),
          h.p
            .class(sx(styles.demoVideoCaption))
            .children(
              "Placeholder for a looping silent recording (16:9, muted autoplay). Replace with ",
              h.code.class(sx(styles.demoVideoCode)).children("/nixappstore/demo.mp4"),
              " in DemoPage.ts.",
            ),
        ),
      ),

    /* End of demo CTA leading to /publish */
    h.section.class(sx(styles.demoEndCta)).children(
      h.span.class(sx(styles.pillTag)).children("For App Authors"),
      h.h2
        .class(sx(styles.demoEndHeading))
        .children("Add one-click Nix installs to your own app."),
      h.p
        .class(sx(styles.demoEndSub))
        .children(
          "Read the step-by-step publishing guide (formatted for both developers and LLMs) to wire up the Install with Nix App Store button and nix-app-store:// protocol.",
        ),
      h.a
        .class(sx(styles.link, styles.primaryDownloadPill))
        .attr("href", "/nixappstore/publish")
        .on(
          "click",
          (e) => (isPrimaryNavClick(e) ? onNavigate("publish") : undefined),
          { preventDefault: true },
        )
        .children("Publish Your App", ArrowRightIcon(h, 17)),
    ),
  );
}
