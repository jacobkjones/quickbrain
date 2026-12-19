# Publication checklist

Before changing visibility, review every branch and tag that will become public.

- Fetch full history and run the [local checks](../CONTRIBUTING.md). The pattern scan catches common credential formats and home paths. Review author and committer addresses, commit messages, filenames, binary assets, issue history, workflow logs and artifacts by hand for personal data.
- Check the repository owner in CODEOWNERS and confirm both main rulesets are active. Require a pull request, both Python checks and resolved conversations for everyone. Only the owner should be able to bypass the review requirement on a pull request.
- Test each runner you plan to recommend for unattended use with invented notes and chats in an isolated profile. Record the CLI version, model and tool restrictions. Inspect both previews, test a review and confirm that the runner leaves the wiki unchanged. A simulated CLI test or an empty doctor probe alone cannot verify these behaviors.

When the repository becomes public, verify these settings before inviting contributions.

- Enable private vulnerability reporting, secret scanning and push protection. Confirm that the private reporting link in the Security tab works.
- Require approval for all outside contributors' fork workflows. Keep the workflow token read-only and check workflow changes before approving a run.
- Check that a contributor pull request requests the owner's review, requires both test jobs and loses approval after a new commit.
- Replace the private-repository notice on quickbrain.dev with the repository and installation links. Test the clone command without credentials.
