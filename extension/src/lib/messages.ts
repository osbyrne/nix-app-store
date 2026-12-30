import { Schema } from "effect";
import { DetectionResultSchema } from "./protocol";
import { GithubInspectionSchema } from "./github";

export const InspectGithubRepoRequestSchema = Schema.Struct({
  type: Schema.Literal("INSPECT_GITHUB_REPO"),
  owner: Schema.String,
  repo: Schema.String,
  hasFlakeNixHint: Schema.Boolean,
});

export const ReportDetectionRequestSchema = Schema.Struct({
  type: Schema.Literal("REPORT_DETECTION"),
  detection: Schema.NullOr(DetectionResultSchema),
});

export const GetTabDetectionRequestSchema = Schema.Struct({
  type: Schema.Literal("GET_TAB_DETECTION"),
  tabId: Schema.Number,
});

export const ExtensionMessageSchema = Schema.Union([
  InspectGithubRepoRequestSchema,
  ReportDetectionRequestSchema,
  GetTabDetectionRequestSchema,
]);
export type ExtensionMessage = typeof ExtensionMessageSchema.Type;

export const InspectGithubRepoResponseSchema = Schema.Struct({
  ok: Schema.Boolean,
  inspection: Schema.NullOr(GithubInspectionSchema),
});
export type InspectGithubRepoResponse = typeof InspectGithubRepoResponseSchema.Type;
