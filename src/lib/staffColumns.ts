/**
 * Staff directory columns readable by every business member.
 *
 * `date_of_birth` and `emergency_contact` are deliberately absent: the
 * `authenticated` role holds no SELECT on them (migration
 * `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql`). Selecting `*` or
 * naming those columns fails outright, so every staff read must use this list.
 *
 * `functional_role_id` is absent for a different reason: it is not a column on
 * `staff`. Functional roles are many-to-many and live in `staff_functional_roles`
 * (unique on `staff_id, functional_role_id`), read through `useToolAccess`. A
 * scalar column on `staff` would be lossy. `027_functional_roles.sql` only added
 * it on installs that replayed that migration; production never had it, so naming
 * it here made every staff read fail. Do not re-add it.
 *
 * The explicit literal type is deliberate: Supabase's `select()` only infers the
 * row shape when it receives a string *literal*, and a computed `.join()` widens
 * to `string`. Keeping the annotation preserves type inference at every call site.
 *
 * Use `staff_visible_birthdays()` for the birthday projection and
 * `staff_hr_sensitive()` for the member's own or an owner/admin HR read.
 */
export const STAFF_DIRECTORY_COLUMNS: 'id, business_id, user_id, name, email, role, created_at, updated_at, full_name, job_title, active, is_active, phone, department, avatar_url, is_beta_tester, onboarding_completed, bio, hobbies, location, pronouns, active_role, member_kind' = 'id, business_id, user_id, name, email, role, created_at, updated_at, full_name, job_title, active, is_active, phone, department, avatar_url, is_beta_tester, onboarding_completed, bio, hobbies, location, pronouns, active_role, member_kind';

export type StaffVisibleBirthday = {
  staff_id: string;
  display_name: string | null;
  department: string | null;
  avatar_url: string | null;
  birth_month: number;
  birth_day: number;
};
