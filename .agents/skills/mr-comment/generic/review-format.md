# MR and PR format

Use `[<verified Jira key>] <final implementation summary>` with at most eight summary words. For direct requests omit the prefix and identify the spec in the fallback Jira section.

Follow the target repository template, including heading order, prompts and proof placement. If no template is available, prepare this fallback, create the review without a body, read back the result, and write the fallback inside the managed region.

```markdown
# Jira ticket
<Verified Jira URL or a short description of the direct request>

# Experiment Id
<Experiment ID>

# Problem(s) / Goal(s)
<Brief description of the issue or capability.>

# Benefit(s)
<Expected user or operational benefit.>

# Change(s)
- <Feature-level change delivered by this review.>

# Acceptance criteria(s)
| Acceptance criteria | Proof |
| --- | --- |
| <Criterion from the spec> | <Reviewer-accessible current proof> |
```

Omit Experiment Id without an experiment. Support each criterion with reviewer-accessible backend request/response or debugger evidence, UI screenshots or Playwright captures. Verify access and disclose missing checks. Reconcile stale agent-owned sections against the latest description and preserve unrelated edits and applicable proof.

## Verify the hosted result

Read the current native review and record its URL, source revision, title and body. For the fallback, render proof by acceptance criterion. Pass the body without marker lines as `fallbackDescription` to `review_metadata.py refresh` with the current title and description as `priorTitle` and `priorDescription`. Write only the managed region. For an existing review, preserve its title and text outside the region. A repository template keeps its own headings and proof placement.

For readback, pass `repositoryTemplate: false` when verifying the fallback. Supply `jiraTicket` only for a verified Jira issue. Save the expected title and body, `scope.{capability,behavior,acceptance,proof}`, `assessment: {"title":true,"description":true}` and the fresh `readback.{title,description,revision}`.

```sh
python3 scripts/review_metadata.py check --input <metadata.json> --expected-revision <source-sha>
```

A mismatch, missing acceptance evidence or stale source revision blocks delivery.
