# Development

Contributions must be compatible with the MIT license. Do not put credentials, identifying paths, private agreements or registration data into commits.

When investigating a failure, reproduce it first. Record the relevant inputs, observations and suspected cause, consult primary references or official documentation, then check the change against the failing case and unaffected baselines. Keep private paths, credentials and user data out of searches.

Use the tested versions in [Verification](docs/VERIFICATION.md). Run `moon fmt` and `moon info` after API changes. Run `node scripts/check.mjs` and the dashboard tests and production build. Use `npm ci` in dashboard for a fresh installation. Check exported frames and rerun the Chromium tests for UI changes.

Keep node updates limited to their inputs and incident edges. Keep centralized answers in the verifier. Add a failing test or recorded counterexample before fixing a bug. Document seeds, graph ordering, inputs, tolerance, budget, rejected frames and all failures in benchmark changes. Explain every denominator and any retuning. Keep comparisons on paired external channels and add evidence for new dependencies and their licenses.
