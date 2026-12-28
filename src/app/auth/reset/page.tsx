"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";

export default function ResetPage() {
    const router = useRouter();
    const [supabase] = useState(() => createClient());
    const [password, setPassword] = useState("");
    const [error, setError] = useState("");

    const submit = async (e: React.FormEvent) => {
        e.preventDefault();
        if (password.length < 8) return setError("Password minimal 8 karakter.");
        const { error } = await supabase.auth.updateUser({ password });
        if (error) return setError("Tautan tidak berlaku lagi. Minta tautan baru.");
        router.push("/dashboard/home");
    };

    return (
        <main className="min-h-screen bg-[#0E1218] flex items-center justify-center p-4 text-white">
            <form onSubmit={submit} className="w-full max-w-md bg-[#161B22] border border-[#2D303E] rounded-2xl p-8 space-y-5">
                <h1 className="text-2xl font-bold">Password baru</h1>
                <label className="block text-sm font-medium" htmlFor="password">Password</label>
                <input id="password" type="password" required autoComplete="new-password" value={password} onChange={(e) => setPassword(e.target.value)}
                    className="w-full rounded-lg border border-[#2D303E] bg-[#0D1117] px-4 py-3 text-white" />
                {error && <p role="alert" className="text-sm text-red-300">{error}</p>}
                <button className="w-full rounded-lg bg-blue-600 py-3 font-bold hover:bg-blue-500">Simpan</button>
            </form>
        </main>
    );
}
