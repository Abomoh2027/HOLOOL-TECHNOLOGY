import React, { useCallback, useState } from "react";
import { Pressable, Text, View } from "react-native";
import { router, useFocusEffect } from "expo-router";
import { Ionicons } from "@expo/vector-icons";
import { C } from "../constants/theme";
import { Button, Card, EmptyState, ErrorBox, LoadingState, Screen, TopBar } from "../components/ui";
import { fetchNotifications, formatDate, markNotificationRead, readableError } from "../lib/api";
import { useAuth } from "../providers/auth-provider";

export default function NotificationsScreen() {
  const { user } = useAuth();
  const [rows, setRows] = useState<any[]>([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    if (!user) { setRows([]); return; }
    setLoading(true); setError("");
    try { setRows(await fetchNotifications(user.id)); }
    catch (e) { setError(readableError(e)); }
    finally { setLoading(false); }
  }, [user]);

  useFocusEffect(useCallback(() => { load(); }, [load]));

  async function markRead(id: string | null) {
    setBusy(true); setError("");
    try {
      await markNotificationRead(id);
      await load();
    } catch (e) { setError(readableError(e)); }
    finally { setBusy(false); }
  }

  return (
    <Screen scroll contentStyle={{ padding: 20, paddingTop: 13, paddingBottom: 35, gap: 14 }}>
      <TopBar title="الإشعارات" subtitle="آخر التحديثات والتنبيهات" back={() => router.back()} />
      {!user ? (
        <EmptyState icon="lock-closed-outline" title="سجّل الدخول لعرض إشعاراتك" action={<Button title="تسجيل الدخول" onPress={() => router.push("/login")} />} />
      ) : (
        <>
          <View style={{ flexDirection: "row-reverse", justifyContent: "space-between", alignItems: "center" }}>
            <Text style={{ color: C.muted, fontSize: 10 }}>{rows.filter((row) => !row.read_at).length} غير مقروء</Text>
            <Pressable onPress={() => markRead(null)} disabled={busy || rows.every((row) => row.read_at)}>
              <Text style={{ color: C.primary, fontSize: 11, fontWeight: "800" }}>تعليم الكل كمقروء</Text>
            </Pressable>
          </View>
          {loading ? <LoadingState label="جارٍ تحميل الإشعارات..." /> : error ? <ErrorBox message={error} onRetry={load} /> : rows.length === 0 ? (
            <EmptyState icon="notifications-outline" title="لا توجد إشعارات حالياً" subtitle="سنظهر هنا تحديثات الطلبات والدعم والفواتير." />
          ) : (
            <View style={{ gap: 9 }}>
              {rows.map((row) => (
                <Pressable
                  key={row.id}
                  onPress={async () => {
                    if (!row.read_at) await markRead(row.id);
                    if (row.action_url && row.action_url.startsWith("/")) router.push(row.action_url as any);
                  }}
                >
                  <Card style={{ flexDirection: "row-reverse", gap: 11, borderColor: row.read_at ? C.border : "#2D8792" }}>
                    <View style={{ width: 40, height: 40, borderRadius: 14, backgroundColor: row.read_at ? C.surfaceRaised : C.primarySoft, alignItems: "center", justifyContent: "center" }}>
                      <Ionicons name={row.category === "support" ? "headset-outline" : row.category === "finance" ? "wallet-outline" : "notifications-outline"} size={20} color={row.read_at ? C.muted : C.primary} />
                    </View>
                    <View style={{ flex: 1, gap: 5 }}>
                      <View style={{ flexDirection: "row-reverse", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
                        <Text style={{ color: C.text, fontSize: 12, fontWeight: "800", flex: 1, textAlign: "right" }}>{row.title}</Text>
                        {!row.read_at ? <View style={{ width: 7, height: 7, borderRadius: 4, backgroundColor: C.primary }} /> : null}
                      </View>
                      <Text style={{ color: C.textSoft, fontSize: 10, lineHeight: 18, textAlign: "right" }}>{row.body}</Text>
                      <Text style={{ color: C.muted, fontSize: 9, textAlign: "right" }}>{formatDate(row.created_at)}</Text>
                    </View>
                  </Card>
                </Pressable>
              ))}
            </View>
          )}
        </>
      )}
    </Screen>
  );
}
