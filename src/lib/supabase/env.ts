/**
 * Konfigurasi publik Supabase.
 * Bila env belum diisi, dipakai alamat pengganti supaya build dan UI tetap jalan.
 * Login dan data baru berfungsi setelah env asli diisi di Vercel.
 */
export const SUPABASE_URL =
    process.env.NEXT_PUBLIC_SUPABASE_URL || 'https://belum-diisi.supabase.co'
export const SUPABASE_ANON_KEY =
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY || 'belum-diisi'
