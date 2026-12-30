import * as stylex from "@stylexjs/stylex";
import { styles } from "../.generated/styles";

export { styles };

type StyleItem =
  | (typeof styles)[keyof typeof styles]
  | false
  | null
  | undefined;

export function sx(...items: ReadonlyArray<StyleItem>): string {
  return stylex.props(...items).className ?? "";
}
