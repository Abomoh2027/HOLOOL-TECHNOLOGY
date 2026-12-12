import "react-native-url-polyfill/auto";
import AsyncStorage from "@react-native-async-storage/async-storage";
import { createClient } from "@supabase/supabase-js";

const supabaseUrl = process.env.EXPO_PUBLIC_SUPABASE_URL;
const publishableKey = process.env.EXPO_PUBLIC_SUPABASE_PUBLISHABLE_KEY;

export const isSupabaseConfigured = Boolean(
  supabaseUrl &&
  publishableKey &&
  !supabaseUrl.includes("YOUR_") &&
  !publishableKey.includes("YOUR_")
);

export const supabase = isSupabaseConfigured
  ? createClient(supabaseUrl!, publishableKey!, {
      auth: {
        storage: AsyncStorage,
        autoRefreshToken: true,
        persistSession: true,
        detectSessionInUrl: false
      },
      global: {
        headers: {
          "X-Client-Info": "holool-technology-android/1.0.0"
        }
      }
    })
  : null;

export function getDb() {
  if (!supabase) {
    throw new Error("إعداد اتصال Supabase غير مكتمل. راجع ملف mobile/.env.");
  }
  return supabase;
}
