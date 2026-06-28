"use client"

import { Suspense, useEffect, useState } from "react"
import { useRouter, useSearchParams } from "next/navigation"
import MaxWidthWrapper from "@/components/max-width-wrapper"
import Loader from "@/components/Loader"
import { supabase } from "@/lib/supabase"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Button } from "@/components/ui/button"

function AuthCallbackContent() {
  const router = useRouter()
  const searchParams = useSearchParams()
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    const finishAuth = async () => {
      const redirect = searchParams.get("redirect") || "/dashboard"
      const code = searchParams.get("code")
      const errorDescription = searchParams.get("error_description")

      if (errorDescription) {
        setError(errorDescription)
        return
      }

      try {
        if (code) {
          const { error: exchangeError } = await supabase.auth.exchangeCodeForSession(code)

          if (exchangeError) {
            throw exchangeError
          }
        }

        const { data, error: sessionError } = await supabase.auth.getSession()

        if (sessionError) {
          throw sessionError
        }

        // Log out immediately to force manual sign in after verification
        await supabase.auth.signOut()
        
        router.replace("/login?message=Email confirmed successfully! Please sign in.")
      } catch (authError: any) {
        setError(authError.message || "Could not complete email verification.")
      }
    }

    finishAuth()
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

export default function AuthCallbackPage() {
  return (
    <Suspense
      fallback={
        <MaxWidthWrapper className="py-8">
          <Loader />
        </MaxWidthWrapper>
      }
    >
      <AuthCallbackContent />
    </Suspense>
  )
}
