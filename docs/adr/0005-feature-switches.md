# 5. Feature switches live in a table and only policies read them

Status: accepted (2026-12-12)

Slices of a larger feature (the timesheet first) are released behind a feature switch: a row in `feature_switches` with a name and `enabled_at`. A missing row, or one with no `enabled_at`, is off. Admins and super admins see a switched slice while it is off, so it can be reviewed in production as it merges. Only Pundit policies call `FeatureSwitch.on?`; controllers and views ask the policy, so who sees what stays in one place with the role rules, and its specs cover both states. Dev seeds turn every switch on; production switches are turned on from the console (`FeatureSwitch.turn_on!(:timesheet)`). A table was chosen over a gem (Flipper) to avoid a dependency for a handful of on/off switches; names are listed in `FeatureSwitch::NAMES`, so a typo fails validation.
