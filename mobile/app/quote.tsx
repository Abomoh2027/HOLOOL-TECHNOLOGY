import React, { useEffect, useState } from "react";
import { router, useLocalSearchParams } from "expo-router";
import { Text, View } from "react-native";
import { C } from "../constants/theme";
import { Button, Card, Field, Screen, TopBar } from "../components/ui";
import { submitQuoteRequest, readableError } from "../lib/api";
import { useAuth } from "../providers/auth-provider";

export default function QuoteScreen() {
  const params = useLocalSearchParams<{ service_id?: string; name?: string }>();
  const { profile, user } = useAuth();
  const [name, setName] = useState(profile?.display_name || "");
  const [phone, setPhone] = useState(profile?.phone || "");
  const [email, setEmail] = useState(user?.email || "");
  const [organization, setOrganization] = useState("");
  const [sector, setSector] = useState("");
  const [city, setCity] = useState("");
  const [description, setDescription] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [success, setSuccess] = useState("");

  useEffect(() => {
    if (profile?.display_name) setName(profile.display_name);
    if (profile?.phone) setPhone(profile.phone);
    if (user?.email) setEmail(user.email);
  }, [profile, user]);

  async function submit() {
    if (name.trim().length < 2 || phone.trim().length < 5 || description.trim().length < 10) {
      setError("أدخل اسمك ورقم هاتف صحيحاً ووصفاً واضحاً للاحتياج.");
      return;
    }
    setBusy(true); setError(""); setSuccess("");
    try {
      const result = await submitQuoteRequest({
        requester_name: name,
        phone,
        email: email || undefined,
        organization_name: organization || undefined,
        sector: sector || undefined,
        city: city || undefined,
        description,
        service_id: params.service_id || null,
        preferred_contact_method: "phone"
      });
      setSuccess("تم إرسال طلبك بنجاح. رقم المتابعة: " + (result?.request?.reference_code || result?.reference_code || "تم الاستلام"));
      setDescription("");
    } catch (e) {
      setError(readableError(e));
    } finally { setBusy(false); }
  }

  return (
    <Screen scroll contentStyle={{ padding: 20, paddingTop: 13, paddingBottom: 35, gap: 16 }}>
      <TopBar title="طلب عرض سعر" subtitle="أخبرنا بما تحتاج وسنتواصل معك" back={() => router.back()} />
      <Card style={{ backgroundColor: "#0D3654", borderColor: "#28627A" }}>
        <Text style={{ color: C.text, fontSize: 16, fontWeight: "900", textAlign: "right" }}>
          {params.name ? "طلب معلومات عن " + params.name : "ابدأ مشروعك مع حُلول"}
        </Text>
        <Text style={{ color: "#C2D9E7", fontSize: 11, lineHeight: 19, textAlign: "right" }}>
          شاركنا تفاصيل احتياجك. سيقوم فريق المبيعات بمراجعته والتواصل معك لتحديد الحل المناسب.
        </Text>
      </Card>
      <Card style={{ gap: 11 }}>
        <Field label="الاسم الكامل *" value={name} onChangeText={setName} placeholder="الاسم" />
        <Field label="رقم الهاتف *" value={phone} onChangeText={setPhone} placeholder="+967..." keyboardType="phone-pad" />
        <Field label="البريد الإلكتروني" value={email} onChangeText={setEmail} placeholder="name@example.com" keyboardType="email-address" autoCapitalize="none" />
        <Field label="اسم المنشأة" value={organization} onChangeText={setOrganization} placeholder="اسم الشركة أو المؤسسة" />
        <Field label="القطاع" value={sector} onChangeText={setSector} placeholder="تجارة، تعليم، صحة، خدمات..." />
        <Field label="المدينة" value={city} onChangeText={setCity} placeholder="المدينة" />
        <Field label="وصف احتياجك *" value={description} onChangeText={setDescription} placeholder="اكتب تفاصيل المشروع والمتطلبات الأساسية..." multiline />
        {error ? <Text style={{ color: C.danger, textAlign: "right", fontSize: 11 }}>{error}</Text> : null}
        {success ? <Text style={{ color: C.success, textAlign: "right", fontSize: 11, lineHeight: 19 }}>{success}</Text> : null}
        <Button title="إرسال طلب عرض السعر" onPress={submit} loading={busy} icon="send-outline" />
        <Text style={{ color: C.muted, fontSize: 9, lineHeight: 16, textAlign: "center" }}>إرسال الطلب مجاني ولا ينشئ فاتورة أو التزاماً مالياً.</Text>
      </Card>
    </Screen>
  );
}
