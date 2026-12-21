import * as stylex from "@stylexjs/stylex";
import { marker, styles } from "../.generated/styles";

export { marker, styles };

type StyleItem =
  | (typeof styles)[keyof typeof styles]
  | typeof marker
  | false
  | null
  | undefined;

export function sx(...items: ReadonlyArray<StyleItem>): string {
  return stylex.props(...items).className ?? "";
}
