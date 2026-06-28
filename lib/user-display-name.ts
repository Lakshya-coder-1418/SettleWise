import type { User } from "@supabase/supabase-js"

export function getUserDisplayName(user: User | null | undefined) {
  if (!user) return "User"

  const metadataName =
    user.user_metadata?.full_name ||
    user.user_metadata?.name

  return metadataName?.trim() || user.email?.split("@")[0] || "User"
}
