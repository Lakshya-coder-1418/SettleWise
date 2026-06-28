"use client"
import { useState, useEffect } from "react"
import type React from "react"

import { useParams, useRouter } from "next/navigation"
import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Checkbox } from "@/components/ui/checkbox"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import MaxWidthWrapper from "@/components/max-width-wrapper"
import { useAuth } from "@/hooks/use-auth"
import { toast } from "@/hooks/use-toast"
import { supabase } from "@/lib/supabase"
import Loader from "@/components/Loader"

interface Member {
  id: string
  name: string
  email: string
}

export default function EditExpensePage() {
  const params = useParams()
  const { user, loading: authLoading } = useAuth()
  const router = useRouter()
  const [description, setDescription] = useState("")
  const [amount, setAmount] = useState("")
  const [paidBy, setPaidBy] = useState("")
  const [members, setMembers] = useState<Member[]>([])
  const [selectedMembers, setSelectedMembers] = useState<string[]>([])
  const [loading, setLoading] = useState(false)
  const [pageLoading, setPageLoading] = useState(true)

  useEffect(() => {
    if (!authLoading && !user) {
      router.push(`/login?redirect=/groups/${params.id}/expense/${params.expenseId}/edit`)
    }
  }, [user, authLoading, router, params.id, params.expenseId])

  useEffect(() => {
    if (user && params.id && params.expenseId) {
      fetchData()
    }
  }, [user, params.id, params.expenseId])

  const fetchData = async () => {
    try {
      setPageLoading(true)
      
      // 1. Fetch Members
      const { data: memberData } = await supabase
        .from("group_members")
        .select("user_id")
        .eq("group_id", params.id)
      
      if (!memberData) throw new Error("Group members not found")
      
      const membersWithProfiles = await Promise.all(
        memberData.map(async (m) => {
          const { data: p } = await supabase.from("profiles").select("id, name, email").eq("id", m.user_id).single()
          return p ? { id: p.id, name: p.name, email: p.email } : { id: m.user_id, name: "Unknown", email: "" }
        })
      )
      setMembers(membersWithProfiles)

      // 2. Fetch Expense Data
      const { data: expense, error: expenseError } = await supabase
        .from("expenses")
        .select("*")
        .eq("id", params.expenseId)
        .single()

      if (expenseError || !expense) throw expenseError || new Error("Expense not found")

      setDescription(expense.description)
      setAmount(expense.amount.toString())
      setPaidBy(expense.paid_by)

      // 3. Fetch Splits
      const { data: splits } = await supabase
        .from("expense_splits")
        .select("user_id")
        .eq("expense_id", params.expenseId)
      
      if (splits) {
        setSelectedMembers(splits.map(s => s.user_id))
      }

    } catch (error: any) {
      console.error("Error fetching data:", error)
      toast({ title: "Error", description: error.message, variant: "destructive" })
      router.push(`/groups/${params.id}`)
    } finally {
      setPageLoading(false)
    }
  }

  const handleMemberToggle = (memberId: string) => {
    setSelectedMembers((prev) => (prev.includes(memberId) ? prev.filter((id) => id !== memberId) : [...prev, memberId]))
  }

  const distributeAmount = (totalAmount: number, memberCount: number): number[] => {
    if (memberCount === 0) return []
    const baseAmount = Math.floor((totalAmount * 100) / memberCount) / 100
    const remainder = Math.round((totalAmount * 100) % memberCount)
    const amounts = new Array(memberCount).fill(baseAmount)
    for (let i = 0; i < remainder; i++) amounts[i] += 0.01
    return amounts.map((amount) => Math.round(amount * 100) / 100)
  }

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault()
    if (!user || selectedMembers.length === 0) return
    setLoading(true)

    try {
      const expenseAmount = Number.parseFloat(amount)

      // 1. Update the expense
      const { error: expenseError } = await supabase
        .from("expenses")
        .update({
          description,
          amount: expenseAmount,
          paid_by: paidBy,
          split_count: selectedMembers.length,
        })
        .eq("id", params.expenseId)

      if (expenseError) throw expenseError

      // 2. Delete old splits
      const { error: deleteError } = await supabase
        .from("expense_splits")
        .delete()
        .eq("expense_id", params.expenseId)
      
      if (deleteError) throw deleteError

      // 3. Create new splits
      const splitAmounts = distributeAmount(expenseAmount, selectedMembers.length)
      const splits = selectedMembers.map((memberId, index) => ({
        expense_id: params.expenseId,
        user_id: memberId,
        amount: splitAmounts[index],
      }))

      const { error: splitsError } = await supabase.from("expense_splits").insert(splits)
      if (splitsError) throw splitsError

      toast({ title: "Success", description: "Expense updated successfully!" })
      router.push(`/groups/${params.id}`)
    } catch (error: any) {
      console.error("Error updating expense:", error)
      toast({ title: "Error", description: error.message, variant: "destructive" })
    } finally {
      setLoading(false)
    }
  }

  if (authLoading || pageLoading) {
    return <MaxWidthWrapper className="py-8"><Loader /></MaxWidthWrapper>
  }

  const expenseAmountNum = Number.parseFloat(amount) || 0
  const splitAmounts = distributeAmount(expenseAmountNum, selectedMembers.length)

  return (
    <MaxWidthWrapper className="py-8">
      <Card className="max-w-2xl mx-auto">
        <CardHeader>
          <CardTitle>Edit Expense</CardTitle>
          <CardDescription>Update expense details and splits</CardDescription>
        </CardHeader>
        <CardContent>
          <form onSubmit={handleSubmit} className="space-y-6">
            <div className="space-y-2">
              <Label htmlFor="description">Description</Label>
              <Input id="description" value={description} onChange={(e) => setDescription(e.target.value)} required />
            </div>
            <div className="space-y-2">
              <Label htmlFor="amount">Amount ($)</Label>
              <Input id="amount" type="number" step="0.01" value={amount} onChange={(e) => setAmount(e.target.value)} required />
            </div>
            <div className="space-y-2">
              <Label htmlFor="paidBy">Paid by</Label>
              <Select value={paidBy} onValueChange={setPaidBy}>
                <SelectTrigger><SelectValue placeholder="Select who paid" /></SelectTrigger>
                <SelectContent>
                  {members.map((m) => <SelectItem key={m.id} value={m.id}>{m.name}</SelectItem>)}
                </SelectContent>
              </Select>
            </div>
            <div className="space-y-3">
              <Label>Split between</Label>
              <div className="space-y-2">
                {members.map((m) => (
                  <div key={m.id} className="flex items-center space-x-2">
                    <Checkbox id={m.id} checked={selectedMembers.includes(m.id)} onCheckedChange={() => handleMemberToggle(m.id)} />
                    <Label htmlFor={m.id} className="flex-1">{m.name}</Label>
                    {selectedMembers.includes(m.id) && amount && (
                      <span className="text-sm text-muted-foreground">
                        ${splitAmounts[selectedMembers.indexOf(m.id)]?.toFixed(2) || "0.00"}
                      </span>
                    )}
                  </div>
                ))}
              </div>
            </div>
            <div className="flex gap-4">
              <Button type="submit" disabled={loading || selectedMembers.length === 0}>
                {loading ? "Updating..." : "Update Expense"}
              </Button>
              <Button type="button" variant="outline" onClick={() => router.back()}>Cancel</Button>
            </div>
          </form>
        </CardContent>
      </Card>
    </MaxWidthWrapper>
  )
}
