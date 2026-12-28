"use client";

import { useState } from "react";
import Link from "next/link";
import { createClient } from "@/lib/supabase/client";

export default function RecoveryPage() {
    const [email, setEmail] = useState("");
    const [message, setMessage] = useState("");
    const [loading, setLoading] = useState(false);

    const submit = async (e: React.FormEvent) => {
        e.preventDefault();
        setLoading(true);
        const { error } = await createClient().auth.resetPasswordForEmail(email.trim().toLowerCase(), {
            redirectTo: `${window.location.origin}/auth/reset`,
        });
        setMessage(error ? "Email belum bisa dikirim. Coba lagi nanti." : "Jika email terdaftar, tautan reset sudah dikirim.");
        setLoading(false);
    };

    return (
        <main className="min-h-screen bg-[#0E1218] flex items-center justify-center p-4 text-white">
            <form onSubmit={submit} className="w-full max-w-md bg-[#161B22] border border-[#2D303E] rounded-2xl p-8 space-y-5">
                <div>
                    <h1 className="text-2xl font-bold">Lupa password</h1>
                    <p className="mt-1 text-sm text-gray-400">Masukkan email Anda untuk menerima tautan reset.</p>
                </div>
                <label className="block text-sm font-medium" htmlFor="email">Email</label>
                <input id="email" type="email" required autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)}
                    className="w-full rounded-lg border border-[#2D303E] bg-[#0D1117] px-4 py-3 text-white" />
                {message && <p role="status" className="text-sm text-gray-300">{message}</p>}
                <button disabled={loading} className="w-full rounded-lg bg-blue-600 py-3 font-bold hover:bg-blue-500 disabled:opacity-60">
                    {loading ? "Mengirim..." : "Kirim tautan"}
                </button>
                <Link href="/auth/login" className="block text-center text-sm text-gray-400 hover:text-white">Kembali ke halaman masuk</Link>
            </form>
        </main>
    );
}
