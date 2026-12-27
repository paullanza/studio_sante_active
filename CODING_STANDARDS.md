# Coding standards

Rules for code in this app that the code itself doesn't make obvious. A starting list, moved out of `CLAUDE.md`; how this file grows (layers, rule numbers) is still to be decided.

- **Role checks go in policies.** Use the `ApplicationPolicy::RoleHelpers` predicates in a policy or a policy `Scope`; controllers and views ask the policy (`policy(record).update?`). `admin?` and `super_admin?` are separate on purpose.
- **Controller instance variables always get a value.** Never write `@ivar = value if condition` without an else: the view crashes on the other path. Default to `[]`, as `SessionsController#load_staff` does.
- **Retired enum values keep their ordinal.** Comment the value out instead of deleting it, so its number isn't reused.
- **The route-by-role matrix stays current.** Update `spec/requests/role_access_spec.rb` whenever a route or its access changes.
