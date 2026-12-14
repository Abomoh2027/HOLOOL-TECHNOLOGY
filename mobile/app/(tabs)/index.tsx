import React, { useCallback, useEffect, useState } from "react";
import { Pressable, RefreshControl, ScrollView, Text, View } from "react-native";
import { router } from "expo-router";
import { Ionicons } from "@expo/vector-icons";
import { C } from "../../constants/theme";
import { BrandMark, Button, Card, ErrorBox, IconButton, LoadingState, Pill, Row, SectionTitle, TopBar } from "../../components/ui";
import { fetchServices, type ServiceItem } from "../../lib/api";
import { useAuth } from "../../providers/auth-provider";
import { getDb } from "../../lib/supabase";

const iconFor = (slug: string): keyof typeof Ionicons.glyphMap => {
  if (slug.includes("erp")) return "grid";
  if (slug.includes("crm")) return "people";
  if (slug.includes("school") || slug.includes("university")) return "school";
  if (slug.includes("clinic") || slug.includes("hospital")) return "medkit";
  if (slug.includes("network") || slug.includes("server")) return "hardware-chip";
  if (slug.includes("website")) return "globe";
  if (slug.includes("camera")) return "videocam";
  if (slug.includes("support")) return "headset";
  return "apps";
};

export default function HomeScreen() {
  const { user, profile } = useAuth();
  const [services, setServices] = useState<ServiceItem[]>([]);
  const [busy, setBusy] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const [error, setError] = useState("");
  const [unread, setUnread] = useState(0);

  const load = useCallback(async () => {
    try {
      setError("");
      const rows = await fetchServices();
      setServices(rows.slice(0, 6));
    } catch (e) {
      setError(e instanceof Error ? e.message : "تعذر تحميل الخدمات حالياً.");
    } finally {
      setBusy(false);
      setRefreshing(false);
    }
  }, []);

  useEffect(() => { load(); }, [load]);

  useEffect(() => {
    if (!user) { setUnread(0); return; }
    let mounted = true;
    getDb().from("notifications").select("id", { count: "exact", head: true })
      .eq("user_id", user.id).is("read_at", null)
      .then(
        ({ count }) => { if (mounted) setUnread(count || 0); },
        () => undefined
      );
    return () => { mounted = false; };
  }, [user]);

  return (
    <ScrollView
      style={{ flex: 1, backgroundColor: C.background }}
      contentContainerStyle={{ paddingHorizontal: 20, paddingTop: 13, paddingBottom: 34, gap: 23 }}
      showsVerticalScrollIndicator={false}
      refreshControl={<RefreshControl refreshing={refreshing} onRefresh={() => { setRefreshing(true); load(); }} tintColor={C.primary} />}
    >
      <TopBar
        title="حُلول للتقنية"
        subtitle="حلول تقنية تبني نجاحك"
        right={<Row><IconButton icon="notifications-outline" badge={unread} accessibilityLabel="الإشعارات" onPress={() => router.push("/notifications")} /><BrandMark size={42} /></Row>}
      />

      <View style={{
        borderRadius: 28, padding: 21, gap: 17, overflow: "hidden",
        backgroundColor: "#0D3654", borderWidth: 1, borderColor: "#28627A"
      }}>
        <View style={{ position: "absolute", left: -44, top: -50, width: 190, height: 190, borderRadius: 100, backgroundColor: "rgba(34,183,194,0.12)" }} />
        <View style={{ position: "absolute", left: 92, bottom: -96, width: 220, height: 220, borderRadius: 120, borderWidth: 1, borderColor: "rgba(126,225,228,0.15)" }} />
        <Pill tone="success">منصة حُلول الرقمية</Pill>
        <View style={{ gap: 8 }}>
          <Text style={{ color: C.text, fontSize: 24, lineHeight: 34, fontWeight: "900", textAlign: "right" }}>
            {"التقنية المناسبة،\nلأعمال أكثر ذكاءً"}
          </Text>
          <Text style={{ color: "#C2D9E7", fontSize: 12, lineHeight: 21, textAlign: "right" }}>
            اكتشف خدماتنا، اطلب الحل الذي تحتاجه، وتابع أعمالك مع فريق حُلول من مكان واحد.
          </Text>
        </View>
        <Row style={{ justifyContent: "flex-start" }}>
          <Button title="اطلب خدمة الآن" onPress={() => router.push("/quote")} icon="arrow-back" style={{ minWidth: 160 }} />
          <Pressable onPress={() => router.push("/(tabs)/services")} style={{ minHeight: 46, justifyContent: "center", paddingHorizontal: 12 }}>
            <Text style={{ color: C.textSoft, fontSize: 12, fontWeight: "700" }}>تصفح الخدمات</Text>
          </Pressable>
        </Row>
        <View style={{ flexDirection: "row-reverse", gap: 14, marginTop: 2 }}>
          {[["shield-checkmark-outline", "جودة وموثوقية"], ["headset-outline", "دعم متواصل"]].map(([icon, label]) => (
            <View key={label} style={{ flexDirection: "row-reverse", alignItems: "center", gap: 5 }}>
              <Ionicons name={icon as keyof typeof Ionicons.glyphMap} color="#80DBD8" size={15} />
              <Text style={{ color: "#C9DFE9", fontSize: 10 }}>{label}</Text>
            </View>
          ))}
        </View>
      </View>

      <View style={{ gap: 12 }}>
        <SectionTitle title="ماذا تحتاج اليوم؟" subtitle="اختصارات توصلك مباشرة إلى الخدمة" />
        <View style={{ flexDirection: "row-reverse", flexWrap: "wrap", gap: 9 }}>
          {[
            { icon: "document-text-outline", title: "طلب عرض سعر", onPress: () => router.push("/quote") },
            { icon: "chatbubble-ellipses-outline", title: "تواصل معنا", onPress: () => router.push("/contact") },
            { icon: "headset-outline", title: "الدعم الفني", onPress: () => router.push("/support") },
            { icon: "sparkles-outline", title: "المساعد الذكي", onPress: () => router.push("/assistant") }
          ].map((item) => (
            <Pressable key={item.title} onPress={item.onPress} style={{
              width: "48%", minHeight: 78, flexGrow: 1, backgroundColor: C.surface,
              borderColor: C.border, borderWidth: 1, borderRadius: 17, padding: 13,
              justifyContent: "center", gap: 8
            }}>
              <Ionicons name={item.icon as keyof typeof Ionicons.glyphMap} size={22} color={C.primary} />
              <Text style={{ color: C.text, fontSize: 12, fontWeight: "700", textAlign: "right" }}>{item.title}</Text>
            </Pressable>
          ))}
        </View>
      </View>

      <View style={{ gap: 12 }}>
        <SectionTitle title="خدمات مختارة" action="عرض الكل" onAction={() => router.push("/(tabs)/services")} />
        {busy ? <LoadingState label="نجهّز لك الخدمات..." /> : error ? <ErrorBox message={error} onRetry={load} /> : (
          <View style={{ gap: 10 }}>
            {services.map((service) => (
              <Pressable key={service.id} onPress={() => router.push({ pathname: "/service/[id]", params: { id: service.id } })}>
                <Card style={{ flexDirection: "row-reverse", alignItems: "center", padding: 14 }}>
                  <View style={{ width: 46, height: 46, borderRadius: 16, backgroundColor: C.primarySoft, alignItems: "center", justifyContent: "center" }}>
                    <Ionicons name={iconFor(service.slug)} size={23} color={C.primary} />
                  </View>
                  <View style={{ flex: 1, alignItems: "flex-end", gap: 5 }}>
                    <Text style={{ color: C.text, fontSize: 13, fontWeight: "800", textAlign: "right" }}>{service.name}</Text>
                    <Text numberOfLines={2} style={{ color: C.muted, fontSize: 10, lineHeight: 17, textAlign: "right" }}>{service.short_description}</Text>
                  </View>
                  <Ionicons name="chevron-back" size={18} color={C.muted} />
                </Card>
              </Pressable>
            ))}
          </View>
        )}
      </View>

      <Card style={{ gap: 12, padding: 18 }}>
        <Row>
          <View style={{ flex: 1, gap: 4 }}>
            <Text style={{ color: C.text, fontSize: 14, fontWeight: "800", textAlign: "right" }}>هل لديك فكرة مشروع؟</Text>
            <Text style={{ color: C.muted, fontSize: 11, lineHeight: 18, textAlign: "right" }}>فريقنا يساعدك على تحويل احتياجك إلى حل عملي.</Text>
          </View>
          <View style={{ width: 44, height: 44, borderRadius: 15, backgroundColor: C.primarySoft, justifyContent: "center", alignItems: "center" }}>
            <Ionicons name="bulb-outline" size={23} color={C.primary} />
          </View>
        </Row>
        <Button title="ابدأ مشروعك معنا" variant="secondary" onPress={() => router.push("/quote")} />
      </Card>

      <Text style={{ color: "#688196", fontSize: 9, textAlign: "center" }}>
        مرحباً {profile?.display_name || user?.email?.split("@")[0] || "بك"} · HOLOOL TECHNOLOGY
      </Text>
    </ScrollView>
  );
}
