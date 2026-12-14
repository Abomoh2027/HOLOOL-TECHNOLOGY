import React, { useEffect, useState } from "react";
import { router, useLocalSearchParams } from "expo-router";
import { Text, View } from "react-native";
import { Ionicons } from "@expo/vector-icons";
import { C } from "../../constants/theme";
import { Button, Card, ErrorBox, LoadingState, Pill, Screen, SectionTitle, TopBar } from "../../components/ui";
import { fetchServices, type ServiceItem } from "../../lib/api";

export default function ServiceDetailScreen() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const [service, setService] = useState<ServiceItem | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  useEffect(() => {
    let mounted = true;
    fetchServices().then((rows) => {
      if (mounted) setService(rows.find((item) => item.id === id) || null);
    }).catch((e) => {
      if (mounted) setError(e instanceof Error ? e.message : "تعذر تحميل بيانات الخدمة.");
    }).finally(() => { if (mounted) setLoading(false); });
    return () => { mounted = false; };
  }, [id]);

  return (
    <Screen scroll contentStyle={{ padding: 20, paddingTop: 13, paddingBottom: 35, gap: 15 }}>
      <TopBar title="تفاصيل الخدمة" subtitle="حلول تقنية تناسب عملك" back={() => router.back()} />
      {loading ? <LoadingState label="جارٍ تحميل الخدمة..." /> : error ? <ErrorBox message={error} /> : !service ? (
        <Text style={{ color: C.muted, textAlign: "center" }}>الخدمة غير متاحة حالياً.</Text>
      ) : (
        <>
          <Card style={{ backgroundColor: "#0D3654", borderColor: "#28627A", gap: 12 }}>
            <View style={{ width: 60, height: 60, borderRadius: 20, backgroundColor: C.primarySoft, justifyContent: "center", alignItems: "center", alignSelf: "flex-end" }}>
              <Ionicons name="layers-outline" size={29} color={C.primary} />
            </View>
            {service.is_featured ? <Pill tone="success">خدمة مميزة</Pill> : null}
            <Text style={{ color: C.text, fontSize: 22, fontWeight: "900", textAlign: "right" }}>{service.name}</Text>
            <Text style={{ color: "#C2D9E7", fontSize: 12, lineHeight: 21, textAlign: "right" }}>{service.short_description}</Text>
          </Card>
          <SectionTitle title="عن الخدمة" />
          <Card>
            <Text style={{ color: C.textSoft, textAlign: "right", fontSize: 12, lineHeight: 22 }}>
              {service.description || service.short_description || "تواصل مع فريق حُلول لمناقشة تفاصيل هذه الخدمة وتحديد النطاق المناسب."}
            </Text>
          </Card>
          {service.features?.length ? (
            <>
              <SectionTitle title="مميزات الخدمة" />
              <Card style={{ gap: 10 }}>
                {service.features.map((feature: any, index) => (
                  <View key={index} style={{ flexDirection: "row-reverse", gap: 8, alignItems: "center" }}>
                    <Ionicons name="checkmark-circle" size={17} color={C.success} />
                    <Text style={{ flex: 1, color: C.textSoft, fontSize: 11, textAlign: "right" }}>{typeof feature === "string" ? feature : feature?.title || feature?.name || "ميزة متاحة"}</Text>
                  </View>
                ))}
              </Card>
            </>
          ) : null}
          <Card style={{ gap: 11 }}>
            <Text style={{ color: C.text, fontSize: 14, fontWeight: "800", textAlign: "right" }}>هل تناسبك هذه الخدمة؟</Text>
            <Text style={{ color: C.muted, fontSize: 11, lineHeight: 18, textAlign: "right" }}>أرسل متطلباتك، وسيساعدك فريق حُلول في تحديد نطاق العمل والتكلفة المتوقعة.</Text>
            <Button title="اطلب عرض سعر لهذه الخدمة" icon="document-text-outline" onPress={() => router.push({ pathname: "/quote", params: { service_id: service.id, name: service.name } })} />
            <Button title="تواصل مع فريق حُلول" variant="secondary" onPress={() => router.push("/contact")} />
          </Card>
        </>
      )}
    </Screen>
  );
}
