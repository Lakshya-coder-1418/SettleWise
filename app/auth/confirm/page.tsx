"use client"

import { Suspense, useEffect, useState } from "react"
import type { EmailOtpType } from "@supabase/supabase-js"
import { useRouter, useSearchParams } from "next/navigation"
import MaxWidthWrapper from "@/components/max-width-wrapper"
import Loader from "@/components/Loader"
import { supabase } from "@/lib/supabase"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Button } from "@/components/ui/button"

function AuthConfirmContent() {
  const router = useRouter()
  const searchParams = useSearchParams()
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    const confirmEmail = async () => {
      const tokenHash = searchParams.get("token_hash")
      const type = searchParams.get("type") as EmailOtpType | null
      const redirect = searchParams.get("redirect") || "/dashboard"

      if (!tokenHash || !type) {
        setError("This confirmation link is missing required information.")
        return
      }

      const { error: verifyError } = await supabase.auth.verifyOtp({
        token_hash: tokenHash,
        type,
      })

      if (verifyError) {
        setError(verifyError.message)
        return
      }

      router.replace(redirect)
    }

    confirmEmail()
  }, [router, searchParams])

  if (error) {
    return (
      <MaxWidthWrapper className="py-8">
        <Card className="max-w-md mx-auto">
          <CardHeader>
            <CardTitle>Email Verification</CardTitle>
            <CardDescription>{error}</CardDescription>
          </CardHeader>
          <CardContent>
            <Button className="w-full" onClick={() => router.push("/login")}>
              Go to Login
            </Button>
          </CardContent>
        </Card>
      </MaxWidthWrapper>
    )
  }

  return (
    <MaxWidthWrapper className="py-8">
      <Loader />
    </MaxWidthWrapper>
  )
}

export default function AuthConfirmPage() {
  return (
    <Suspense
      fallback={
        <MaxWidthWrapper className="py-8">
          <Loader />
        </MaxWidthWrapper>
      }
    >
      <AuthConfirmContent />
    </Suspense>
  )
}
