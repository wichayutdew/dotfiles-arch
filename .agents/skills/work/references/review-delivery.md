# Review delivery

Use `python3 scripts/review_delivery.py prepare --input <publication.json>` to validate and print the content digest. Input fields:

| Field | Value |
| --- | --- |
| `kind`, `host` | `gitlab` or `github`, logical host |
| `sourceProject`, `targetProject` | Verified namespace/repository paths, including fork identities |
| `sourceBranch`, `targetBranch` | Approved branch names |
| `expectedHeadSha`, optional `expectedTargetSha` | Full source SHA and verified stack-parent SHA |
| `title`, `draft` | [Review title](../generic/review-format.md), boolean (default true) |
| `repositoryTemplate`, `jiraTicket` | Boolean indicating a verified repository template and optional verified Jira key |
| `description`, `fallbackDescription` | With a verified template, supply its rendered description. Otherwise supply the checked fallback and omit `description`. |
| `evidence` | The checked evidence object for the source head; its rendered table must occur in `description` when supplied |

Other fields are rejected. The delivery helper rejects missing, stale or failed proof. It validates the proof in the repository template or in the preflight-only fallback before creation. With a fallback it leaves the body unset, so read back the host defaults and add the checked fallback only in the managed region. The legacy payload without `repositoryTemplate` remains supported for existing integrations. The helper creates or reconciles the review. The publication workflow handles the push and any later metadata edits.

`upsert --input <publication.json> [--journal <journal.json>]` is read-only: verify both projects and branch heads, paginate reviews, and reconcile the complete source/target tuple. For an authorized creation, save `{"digest":"<prepare output>","evidence":"<existing user authorization reference>"}` and add `--apply --approval <approval.json> --journal <journal.json>`. This records authorization already granted; it does not require another user confirmation. Keep the journal under task artifacts. The CLI locks it, records uncertainty before creation, verifies the returned review and preserves confirmed IDs. In managed proxy mode only, an explicitly configured `WORKFLOW_SKILLS_PROXY_AUDIT_SUFFIX` is permitted; every other body difference fails. After a timeout, rerun the same intent to reconcile; an uncertain write with no visible matching review requires investigation, never a blind retry. Closed or ambiguous matches and moved heads fail with exit 3.

For evidence, run `check-evidence --input <evidence.json> --expected-revision <source-sha>` before MR delivery, then `render-evidence --input <evidence.json> > <region.md>`. Input is `revision`, `environment`, `criteria[]` with every in-scope acceptance criterion ID, and `scenarios[]` containing `scenario`, `status`, `observed`, `evidence` and `criteria[]` mapping it to those IDs. The check requires the exact source revision, a passing observed scenario with an HTTPS Markdown proof link for every listed criterion, and no failed/unexecuted scenario. It checks structure, not whether the declared criteria are complete or links actually open; the agent verifies both against the approved plan and hosted result. Use `render-evidence --by-criterion` to render `Acceptance criteria | Proof` for the fallback. Use the full criterion text in the evidence input. Preserve the scenario table if the repository template calls for it.

Provider contracts: [GitLab merge requests](https://docs.gitlab.com/api/merge_requests/), [GitHub pull requests](https://docs.github.com/en/rest/pulls/pulls). Each skill ships its own transport and state helpers.
