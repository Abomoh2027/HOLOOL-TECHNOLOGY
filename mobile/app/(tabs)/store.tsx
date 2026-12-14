import React, { useCallback, useEffect, useMemo, useState } from "react";
import { Pressable, Text, View } from "react-native";
import { router } from "expo-router";
import { Ionicons } from "@expo/vector-icons";
import { C } from "../../constants/theme";
import { Card, ErrorBox, IconButton, LoadingState, Pill, Screen, SectionTitle, TopBar, Button } from "../../components/ui";
import { fetchStoreCatalog, formatMoney, type StoreItem } from "../../lib/api";
import { useCart } from "../../providers/cart-provider";

export default function StoreScreen() {
  const { add, count } = useCart();
  const [items, setItems] = useState<StoreItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [filter, setFilter] = useState<"all" | "service" | "product" | "package">("all");

  const load = useCallback(async () => {
    setLoading(true);
    setError("");
    try { setItems(await fetchStoreCatalog()); }
    catch (e) { setError(e instanceof Error ? e.message : "تعذر تحميل المتجر."); }
    finally { setLoading(false); }
  }, []);

  useEffect(() => { load(); }, [load]);
  const filtered = useMemo(() => filter === "all" ? items : items.filter((item) => item.type === filter), [items, filter]);

  return (
    <Screen scroll contentStyle={{ paddingHorizontal: 20, paddingTop: 13, paddingBottom: 30, gap: 15 }}>
      <TopBar
        title="متجر حُلول"
        subtitle="خدمات ومنتجات وباقات رقمية"
        right={<IconButton icon="cart-outline" badge={count} accessibilityLabel="السلة" onPress={() => router.push("/cart")} />}
      />
      <Card style={{ backgroundColor: "#0D3654", borderColor: "#28627A", gap: 8 }}>
        <Pill tone="success">كتالوج رسمي</Pill>
        <Text style={{ color: C.text, fontSize: 20, fontWeight: "900", textAlign: "right" }}>حلول أعمالك في مكان واحد</Text>
        <Text style={{ color: "#C2D9E7", fontSize: 11, textAlign: "right", lineHeight: 19 }}>
          الأسعار المباشرة تظهر عند توفر سعر منشور وفعّال. بعض الخدمات تُسعّر حسب احتياج المشروع.
        </Text>
        <Button title="عرض سلة المشتريات" variant="secondary" onPress={() => router.push("/cart")} icon="cart-outline" />
      </Card>
      <View style={{ flexDirection: "row-reverse", gap: 7, flexWrap: "wrap" }}>
        {[["all", "الكل"], ["service", "الخدمات"], ["product", "المنتجات"], ["package", "الباقات"]].map(([key, label]) => (
          <Pressable key={key} onPress={() => setFilter(key as any)} style={{
            borderRadius: 30, borderWidth: 1, paddingHorizontal: 14, paddingVertical: 8,
            borderColor: filter === key ? C.primary : C.border,
            backgroundColor: filter === key ? C.primarySoft : C.surface
          }}>
            <Text style={{ color: filter === key ? C.primary : C.textSoft, fontSize: 10, fontWeight: "700" }}>{label}</Text>
          </Pressable>
        ))}
      </View>
      <SectionTitle title="المنتجات والباقات" subtitle={filtered.length + " عنصر في الكتالوج"} />
      {loading ? <LoadingState label="جارٍ تحميل الكتالوج..." /> : error ? <ErrorBox message={error} onRetry={load} /> : (
        <View style={{ gap: 11 }}>
          {filtered.map((item) => (
            <Card key={item.type + "-" + item.id} style={{ gap: 10 }}>
              <View style={{ flexDirection: "row-reverse", alignItems: "center", gap: 10 }}>
                <View style={{ width: 42, height: 42, borderRadius: 14, backgroundColor: C.primarySoft, justifyContent: "center", alignItems: "center" }}>
                  <Ionicons name={item.type === "product" ? "cube-outline" : item.type === "package" ? "layers-outline" : "construct-outline"} color={C.primary} size={22} />
                </View>
                <View style={{ flex: 1, gap: 4 }}>
                  <Text style={{ color: C.text, textAlign: "right", fontWeight: "800", fontSize: 13 }}>{item.name}</Text>
                  <Text style={{ color: C.muted, textAlign: "right", fontSize: 10 }}>{item.type === "product" ? "منتج" : item.type === "package" ? "باقة" : "خدمة"}</Text>
                </View>
                {item.featured ? <Pill tone="success">مميز</Pill> : null}
              </View>
              <Text style={{ color: C.textSoft, fontSize: 11, lineHeight: 18, textAlign: "right" }}>{item.description || "تفاصيل هذا العنصر متاحة عبر فريق المبيعات."}</Text>
              <View style={{ flexDirection: "row-reverse", alignItems: "center", justifyContent: "space-between", gap: 10 }}>
                <View style={{ flex: 1, alignItems: "flex-end", gap: 4 }}>
                  <Text style={{ color: item.orderable ? C.primary : C.text, fontSize: 13, fontWeight: "900" }}>
                    {item.orderable ? formatMoney(item.price, item.currency) : "حسب عرض السعر"}
                  </Text>
                  <Text style={{ color: C.muted, fontSize: 9 }}>{item.orderable ? "سعر منشور · متاح للطلب" : "اطلب تسعيراً مخصصاً"}</Text>
                </View>
                {item.orderable
                  ? <Button title="أضف للسلة" icon="add" onPress={() => add(item)} style={{ minHeight: 40, paddingHorizontal: 13 }} />
                  : <Button title="اطلب عرض سعر" variant="secondary" onPress={() => router.push({ pathname: "/quote", params: item.type === "service" ? { service_id: item.id } : {} })} style={{ minHeight: 40, paddingHorizontal: 13 }} />
                }
              </View>
            </Card>
          ))}
        </View>
      )}
    </Screen>
  );
}
