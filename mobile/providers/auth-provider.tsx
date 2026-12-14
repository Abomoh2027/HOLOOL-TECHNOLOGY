import React, { createContext, useCallback, useContext, useEffect, useMemo, useState } from "react";
import type { Session, User } from "@supabase/supabase-js";
import { getDb, supabase } from "../lib/supabase";
import { fetchProfile, updateProfile } from "../lib/api";

export type CustomerProfile = {
  id: string;
  display_name: string | null;
  phone: string | null;
  locale: string | null;
  address: string | null;
};

type AuthValue = {
  session: Session | null;
  user: User | null;
  profile: CustomerProfile | null;
  loading: boolean;
  refreshProfile: () => Promise<void>;
  signIn: (email: string, password: string) => Promise<void>;
  signUp: (email: string, password: string, displayName: string) => Promise<{ needsEmailConfirmation: boolean }>;
  signOut: () => Promise<void>;
  saveProfile: (input: { display_name: string; phone: string; address: string }) => Promise<void>;
};

const AuthContext = createContext<AuthValue | undefined>(undefined);

export function AuthProvider({ children }: { children: React.ReactNode }) {
  const [session, setSession] = useState<Session | null>(null);
  const [profile, setProfile] = useState<CustomerProfile | null>(null);
  const [loading, setLoading] = useState(true);

  const refreshProfile = useCallback(async () => {
    if (!supabase) {
      setProfile(null);
      return;
    }
    const { data: userData, error } = await supabase.auth.getUser();
    if (error || !userData.user) {
      setProfile(null);
      return;
    }
    const row = await fetchProfile(userData.user.id);
    setProfile(row as CustomerProfile | null);
  }, []);

  useEffect(() => {
    if (!supabase) {
      setLoading(false);
      return;
    }

    let mounted = true;
    supabase.auth.getSession().then(async ({ data }) => {
      if (!mounted) return;
      setSession(data.session);
      if (data.session?.user) {
        try {
          const row = await fetchProfile(data.session.user.id);
          if (mounted) setProfile(row as CustomerProfile | null);
        } catch {
          if (mounted) setProfile(null);
        }
      }
      if (mounted) setLoading(false);
    }).catch(() => {
      if (mounted) setLoading(false);
    });

    const { data: listener } = supabase.auth.onAuthStateChange((_event, nextSession) => {
      setSession(nextSession);
      if (!nextSession) {
        setProfile(null);
        return;
      }
      // Profile reads happen after the auth callback, avoiding nested auth-lock waits.
      Promise.resolve().then(async () => {
        try {
          const row = await fetchProfile(nextSession.user.id);
          if (mounted) setProfile(row as CustomerProfile | null);
        } catch {
          if (mounted) setProfile(null);
        }
      });
    });

    return () => {
      mounted = false;
      listener.subscription.unsubscribe();
    };
  }, []);

  const signIn = useCallback(async (email: string, password: string) => {
    const db = getDb();
    const { error } = await db.auth.signInWithPassword({ email: email.trim(), password });
    if (error) throw error;
  }, []);

  const signUp = useCallback(async (email: string, password: string, displayName: string) => {
    const db = getDb();
    const { data, error } = await db.auth.signUp({
      email: email.trim(),
      password,
      options: { data: { display_name: displayName.trim(), full_name: displayName.trim() } }
    });
    if (error) throw error;
    if (data.session) setSession(data.session);
    return { needsEmailConfirmation: !data.session };
  }, []);

  const signOut = useCallback(async () => {
    const db = getDb();
    const { error } = await db.auth.signOut();
    if (error) throw error;
    setSession(null);
    setProfile(null);
  }, []);

  const saveProfile = useCallback(async (input: { display_name: string; phone: string; address: string }) => {
    const db = getDb();
    const { data: { user } } = await db.auth.getUser();
    if (!user) throw new Error("يرجى تسجيل الدخول أولاً.");
    const saved = await updateProfile(user.id, input);
    setProfile(saved as CustomerProfile);
  }, []);

  const value = useMemo<AuthValue>(() => ({
    session,
    user: session?.user ?? null,
    profile,
    loading,
    refreshProfile,
    signIn,
    signUp,
    signOut,
    saveProfile
  }), [session, profile, loading, refreshProfile, signIn, signUp, signOut, saveProfile]);

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth() {
  const context = useContext(AuthContext);
  if (!context) throw new Error("useAuth must be used inside AuthProvider");
  return context;
}
