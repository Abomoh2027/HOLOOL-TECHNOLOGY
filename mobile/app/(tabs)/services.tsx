import React, { useCallback, useEffect, useMemo, useState } from "react";
import { Pressable, Text, View } from "react-native";
import { router } from "expo-router";
import { Ionicons } from "@expo/vector-icons";
import { C } from "../../constants/theme";
import { Card, ErrorBox, Field, LoadingState, Screen, SectionTitle, TopBar } from "../../components/ui";
import { fetchServices, type ServiceItem } from "../../lib/api";

const iconFor = (slug: string): keyof typeof Ionicons.glyphMap => {
  if (/erp|crm/.test(slug)) return "grid-outline";
  if (/school|university|training/.test(slug)) return "school-outline";
  if (/clinic|hospital|pharmacy/.test(slug)) return "medkit-outline";
  if (/network|server|data-center/.test(slug)) return "hardware-chip-outline";
  if (/website|mobile-app/.test(slug)) return "phone-portrait-outline";
  if (/camera|cctv/.test(slug)) return "videocam-outline";
  if (/support|maintenance/.test(slug)) return "headset-outline";
  return "layers-outline";
};

export default function ServicesScreen() {
  const [rows, setRows] = useState<ServiceItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [search, setSearch] = useState("");

  const load = useCallback(async () => {
    setLoading(true);
    setError("");
    try { setRows(await fetchServices()); }
    catch (e) { setError(e instanceof Error ? e.message : "تعذر تحميل الخدمات."); }
    finally { setLoading(false); }
  }, []);

  useEffect(() => { load(); }, [load]);
  const filtered = useMemo(() => {
    const term = search.trim().toLocaleLowerCase();
    if (!term) return rows;
    return rows.filter((item) =>
      [item.name, item.short_description, item.slug].some((value) => String(value || "").toLocaleLowerCase().includes(term))
    );
  }, [rows, search]);

  return (
    <Screen scroll contentStyle={{ paddingHorizontal: 20, paddingTop: 13, paddingBottom: 30, gap: 14 }}>
      <TopBar title="خدمات حُلول" subtitle="حلول تناسب احتياجات منشأتك" />
      <Field label="ابحث عن خدمة" value={search} onChangeText={setSearch} placeholder="ERP، مواقع، شبكات، دعم فني..." />
      <SectionTitle title="جميع الخدمات" subtitle={filtered.length + " خدمة متاحة"} />
      {loading ? <LoadingState label="جارٍ تحميل الخدمات..." /> : error ? <ErrorBox message={error} onRetry={load} /> : filtered.length === 0 ? (
        <View style={{ paddingVertical: 35 }}><Text style={{ color: C.muted, textAlign: "center" }}>لا توجد نتائج مطابقة.</Text></View>
      ) : (
        <View style={{ gap: 11 }}>
          {filtered.map((item) => (
            <Pressable key={item.id} onPress={() => router.push({ pathname: "/service/[id]", params: { id: item.id } })}>
              <Card style={{ gap: 10 }}>
                <View style={{ flexDirection: "row-reverse", alignItems: "center", gap: 12 }}>
                  <View style={{ width: 48, height: 48, borderRadius: 16, backgroundColor: C.primarySoft, justifyContent: "center", alignItems: "center" }}>
                    <Ionicons name={iconFor(item.slug)} color={C.primary} size={24} />
                  </View>
                  <View style={{ flex: 1, gap: 5 }}>
                    <Text style={{ color: C.text, fontSize: 13, fontWeight: "800", textAlign: "right" }}>{item.name}</Text>
                    <Text style={{ color: C.muted, fontSize: 10, textAlign: "right" }}>{item.short_description || "حل متكامل من فريق حُلول للتقنية"}</Text>
                  </View>
                  <Ionicons name="chevron-back" size={18} color={C.muted} />
                </View>
                {item.is_featured ? <Text style={{ color: C.primary, fontSize: 10, textAlign: "right" }}>خدمة مميزة</Text> : null}
              </Card>
            </Pressable>
          ))}
        </View>
      )}
    </Screen>
  );
}
