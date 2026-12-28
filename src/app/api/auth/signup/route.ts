import { createClient } from "@/lib/supabase/server";
import { NextRequest, NextResponse } from "next/server";
import { authRateLimit } from '@/lib/rate-limit';
import { z } from 'zod';

const signupSchema = z.object({
  email: z.string().email('Invalid email format'),
  password: z.string().min(6, 'Password must be at least 6 characters'),
  full_name: z.string().min(2, 'Full name must be at least 2 characters'),
  nrp: z.string().regex(/^\d{9,14}$/, 'NRP harus 9-14 digit angka').or(z.literal('')).default(''),
  department: z.string().max(100).default(''),
});

export async function POST(request: NextRequest) {
    try {
        // Apply rate limiting
        const rateLimitResponse = authRateLimit(request);
        if (rateLimitResponse) {
            return rateLimitResponse;
        }

        const supabase = await createClient();
        const body = await request.json();

        // Validate input
        const validationResult = signupSchema.safeParse(body);
        if (!validationResult.success) {
            return NextResponse.json(
                {
                    error: 'Validation failed',
                    details: validationResult.error.issues
                },
                { status: 400 }
            );
        }

        const { email, password, full_name, nrp, department } = validationResult.data;

        // Sign up user
        const { data: authData, error: authError } = await supabase.auth.signUp({
            email: email.toLowerCase().trim(),
            password,
            options: {
                emailRedirectTo: `${new URL(request.url).origin}/auth/login`,
                data: {
                    full_name,
                    nrp,
                    department,
                },
            },
        });

        if (authError) {
            // Database menolak email di luar @student.its.ac.id dan daftar admin
            const ditolak = /database error/i.test(authError.message);
            return NextResponse.json(
                { error: ditolak ? 'Pendaftaran ditolak. Gunakan email @student.its.ac.id.' : authError.message },
                { status: 400 }
            );
        }

        return NextResponse.json({
            success: true,
            needsConfirmation: !authData.session,
        });
    } catch (error) {
        console.error("Signup error:", error);
        return NextResponse.json(
            { error: "Signup failed" },
            { status: 500 }
        );
    }
}
