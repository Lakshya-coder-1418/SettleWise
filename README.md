# SettleWise: Intelligent Group Expense Management

**SettleWise** is a modern full-stack expense management platform that simplifies group payments through intelligent settlement optimization. Built with **Next.js**, **Supabase**, and **PostgreSQL**, it enables users to manage shared expenses, collaborate in groups, and generate optimized settlement plans that reduce unnecessary transactions.

![1782633664122](image/README/1782633664122.png)

---

## ✨ Key Features

* 🔐 Secure authentication using **Supabase Auth**
* 👥 Create and manage multiple expense groups
* 💸 Add, edit, and split expenses among participants
* 📊 Real-time balance updates across all group members
* ⚡ Intelligent settlement optimization using a greedy algorithm
* 🔒 Row-Level Security (RLS) for secure data isolation
* 📱 Fully responsive interface built with Tailwind CSS

---

![1782633817491](image/README/1782633817491.png)

---


## 🧠 How the Settlement Optimization Engine Works

The **Settlement Optimization Engine** is the computational core of SettleWise. It analyzes the net balance of every participant and generates an optimized sequence of transactions that settles all outstanding debts while minimizing the total number of payments.

### Workflow

1. Calculate the net balance for every participant.
2. Separate users into creditors and debtors.
3. Store both groups using priority queues.
4. Match the highest creditor with the highest debtor.
5. Transfer the maximum possible amount.
6. Repeat until every balance becomes zero.

This greedy strategy significantly reduces redundant transactions while ensuring accurate settlements.

---

## 🛠 Technical Architecture

### Frontend

* Next.js (App Router)
* React
* TypeScript
* Tailwind CSS

### Backend

* Supabase
* PostgreSQL
* Supabase Auth
* Row-Level Security (RLS)

### Core Algorithm

* Greedy Algorithm
* Priority Queues (Heaps)
* Net Balance Computation
* Transaction Optimization

### Deployment

* Vercel

---

## 📂 Project Structure

```text
SettleWise/
├── app/
├── components/
├── contexts/
├── hooks/
├── lib/
├── public/
├── scripts/
├── styles/
├── types/
├── Settlement Optimization Engine/
│   ├── code.c
│   └── README.md
└── README.md
```

---

## 📖 Settlement Optimization Engine

The repository includes a standalone implementation of the **Settlement Optimization Engine**, demonstrating the greedy algorithm used to generate optimized debt settlements.

Its documentation is available inside the **Settlement Optimization Engine** directory.

---

## 📜 License

This project is licensed under the MIT License. See the `LICENSE` file for more information.
