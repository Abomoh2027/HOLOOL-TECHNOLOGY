import React, { useCallback, useEffect, useState } from "react";
import { Alert, Linking, Pressable, Switch, Text, View } from "react-native";
import { router, useFocusEffect } from "expo-router";
import Constants from "expo-constants";
import * as Device from "expo-device";
import * as Notifications from "expo-notifications";
import { Ionicons } from "@expo/vector-icons";
import { C } from "../../constants/theme";
import { Button, Card, EmptyState, ErrorBox, Field, LoadingState, Screen, SectionTitle, TopBar } from "../../components/ui";
import { fetchNotificationPreferences, readableError, registerPushDevice, saveNotificationPreferences, submitContactMessage } from "../../lib/api";
import { PRIVACY_URL } from "../../lib/legal";
import { useAuth } from "../../providers/auth-provider";

export default function AccountScreen() {
  const { user, profile, loading: authLoading, saveProfile, signOut } = useAuth();
  const [name, setName] = useState("");
  const [phone, setPhone] = useState("");
  const [address, setAddress] = useState("");
  const [prefs, setPrefs] = useState({
    in_app_enabled: true, push_enabled: true, email_enabled: true,
    whatsapp_enabled: false, marketing_push_opt_in: false
  });
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");

  const loadPreferences = useCallback(async () => {
    if (!user) return;
    try {
      const saved = await fetchNotificationPreferences(user.id);
      setPrefs(saved as typeof prefs);
    } catch (e) {
      setError(readableError(e));
    }
  }, [user]);

  useEffect(() => {
    setName(profile?.display_name || "");
    setPhone(profile?.phone || "");
    setAddress(profile?.address || "");
  }, [profile]);

  useFocusEffect(useCallback(() => { loadPreferences(); }, [loadPreferences]));

  async function saveAccount() {
    setBusy(true); setError(""); setNotice("");
    try {
      await saveProfile({ display_name: name, phone, address });
      setNotice("تم حفظ بيانات حسابك.");
    } catch (e) { setError(readableError(e)); }
    finally { setBusy(false); }
  }

  async function updatePref(key: keyof typeof prefs, value: boolean) {
    if (!user) return;
    const next = { ...prefs, [key]: value };
    setPrefs(next);
    try {
      await saveNotificationPreferences(user.id, next);
      setNotice("تم تحديث تفضيلات الإشعارات.");
    } catch (e) {
      setPrefs(prefs);
      setError(readableError(e));
    }
  }

  async function enablePush() {
    if (!user) return;
    const projectId = Constants.expoConfig?.extra?.eas?.projectId as string | undefined;
    if (!projectId) {
      setError("إشعارات Push تحتاج إلى ربط التطبيق بمشروع Expo EAS وإعداد FCM Android أولاً. الإشعارات داخل التطبيق متاحة الآن.");
      return;
    }
    if (!Device.isDevice) {
      setError("إشعارات Push تحتاج إلى جهاز Android فعلي.");
      return;
    }
    setBusy(true); setError("");
    try {
      const current = await Notifications.getPermissionsAsync();
      let status = current.status;
      if (status !== "granted") status = (await Notifications.requestPermissionsAsync()).status;
      if (status !== "granted") throw new Error("لم تمنح إذن الإشعارات.");
      await Notifications.setNotificationChannelAsync("default", {
        name: "إشعارات حُلول",
        importance: Notifications.AndroidImportance.HIGH,
        vibrationPattern: [0, 250, 200, 250],
        lightColor: C.primary
      });
      const token = (await Notifications.getExpoPushTokenAsync({ projectId })).data;
      await registerPushDevice(token, Device.modelName || "Android");
      await updatePref("push_enabled", true);
      setNotice("تم تسجيل هذا الجهاز لاستقبال الإشعارات.");
    } catch (e) {
      setError(readableError(e));
    } finally { setBusy(false); }
  }

  function requestAccountDeletion() {
    if (!user) return;
    Alert.alert(
      "طلب حذف الحساب",
      "سيصل فريق حُلول طلبك لحذف حسابك وبياناتك الشخصية، وسنؤكد معك التنفيذ. هل تريد المتابعة؟",
      [
        { text: "إلغاء", style: "cancel" },
        {
          text: "إرسال الطلب",
          style: "destructive",
          onPress: async () => {
            setBusy(true); setError(""); setNotice("");
            try {
              await submitContactMessage({
                sender_name: name || profile?.display_name || user.email || "عميل حُلول",
                email: user.email || undefined,
                phone: phone || undefined,
                subject: "طلب حذف الحساب",
                message: "طلب حذف الحساب والبيانات المرتبطة به. معرّف الحساب: " + user.id,
                preferred_contact_method: "email"
              });
              setNotice("وصلنا طلب حذف حسابك. سنتواصل معك لتأكيد التنفيذ.");
            } catch (e) { setError(readableError(e)); }
            finally { setBusy(false); }
          }
        }
      ]
    );
  }

  function openPrivacy() {
    Linking.openURL(PRIVACY_URL).catch(() => setError("تعذر فتح سياسة الخصوصية. حاول لاحقاً."));
  }

  async function exit() {
    try {
      await signOut();
      router.replace("/(tabs)");
    } catch (e) { setError(readableError(e)); }
  }

  if (authLoading) return <Screen><LoadingState label="جارٍ التحقق من الحساب..." /></Screen>;

  if (!user) {
    return (
      <Screen scroll contentStyle={{ paddingHorizontal: 20, paddingTop: 13, paddingBottom: 30, gap: 18 }}>
        <TopBar title="حسابي" subtitle="ملف العميل وتفضيلاته" />
        <Card style={{ alignItems: "center", paddingVertical: 25 }}>
          <View style={{ width: 70, height: 70, borderRadius: 25, backgroundColor: C.primarySoft, alignItems: "center", justifyContent: "center" }}>
            <Ionicons name="person-outline" size={35} color={C.primary} />
          </View>
          <Text style={{ color: C.text, fontWeight: "900", fontSize: 17 }}>أنشئ حسابك في حُلول</Text>
          <Text style={{ color: C.muted, fontSize: 11, textAlign: "center", lineHeight: 19 }}>تابع طلباتك، احفظ بياناتك، واستقبل تحديثات خدماتك في أي وقت.</Text>
          <Button title="تسجيل الدخول أو إنشاء حساب" onPress={() => router.push("/login")} />
        </Card>
        <SectionTitle title="مساعدة سريعة" />
        <Button title="تواصل مع حُلول" variant="secondary" icon="chatbubble-ellipses-outline" onPress={() => router.push("/contact")} />
        <Button title="سياسة الخصوصية" variant="ghost" icon="shield-checkmark-outline" onPress={openPrivacy} />
      </Screen>
    );
  }

  return (
    <Screen scroll contentStyle={{ paddingHorizontal: 20, paddingTop: 13, paddingBottom: 30, gap: 16 }}>
      <TopBar title="حسابي" subtitle="بياناتك وتفضيلات حسابك" />
      <Card style={{ flexDirection: "row-reverse", alignItems: "center" }}>
        <View style={{ width: 52, height: 52, borderRadius: 18, backgroundColor: C.primarySoft, alignItems: "center", justifyContent: "center" }}>
          <Ionicons name="person" size={25} color={C.primary} />
        </View>
        <View style={{ flex: 1, alignItems: "flex-end", gap: 4 }}>
          <Text style={{ color: C.text, fontWeight: "900", fontSize: 14 }}>{profile?.display_name || "عميل حُلول"}</Text>
          <Text style={{ color: C.muted, fontSize: 10 }}>{user.email}</Text>
        </View>
      </Card>

      <SectionTitle title="الملف الشخصي" />
      <Card style={{ gap: 10 }}>
        <Field label="الاسم" value={name} onChangeText={setName} placeholder="الاسم الكامل" />
        <Field label="رقم الهاتف" value={phone} onChangeText={setPhone} placeholder="+967..." keyboardType="phone-pad" />
        <Field label="العنوان" value={address} onChangeText={setAddress} placeholder="المدينة، المنطقة أو العنوان" />
        <Button title="حفظ البيانات" onPress={saveAccount} loading={busy} />
      </Card>

      <SectionTitle title="تفضيلات الإشعارات" subtitle="اختر القنوات التي تفضّل استقبال التحديثات عبرها" />
      <Card style={{ gap: 3 }}>
        {[
          ["in_app_enabled", "إشعارات داخل التطبيق", "تظهر في مركز الإشعارات"],
          ["push_enabled", "إشعارات الجهاز", "تنبيهات على شاشة الهاتف"],
          ["email_enabled", "البريد الإلكتروني", "التحديثات على بريد الحساب"],
          ["whatsapp_enabled", "واتساب", "عند تفعيل الخدمة والموافقة"],
          ["marketing_push_opt_in", "العروض والتحديثات التسويقية", "اختياري، ولا يتم تفعيله افتراضياً"]
        ].map(([key, title, caption]) => (
          <View key={key} style={{ flexDirection: "row-reverse", alignItems: "center", justifyContent: "space-between", paddingVertical: 10, borderBottomWidth: key === "marketing_push_opt_in" ? 0 : 1, borderBottomColor: C.border }}>
            <View style={{ flex: 1, alignItems: "flex-end", gap: 3 }}>
              <Text style={{ color: C.text, fontSize: 12, fontWeight: "700" }}>{title}</Text>
              <Text style={{ color: C.muted, fontSize: 9, textAlign: "right" }}>{caption}</Text>
            </View>
            <Switch value={Boolean(prefs[key as keyof typeof prefs])} onValueChange={(value) => updatePref(key as keyof typeof prefs, value)} trackColor={{ false: C.border, true: C.primaryDeep }} thumbColor={prefs[key as keyof typeof prefs] ? C.primary : "#C5D0D9"} />
          </View>
        ))}
        <Button title="تفعيل إشعارات هذا الجهاز" variant="secondary" onPress={enablePush} loading={busy} icon="notifications-outline" />
      </Card>

      <SectionTitle title="الخدمات والمساعدة" />
      <Card style={{ gap: 5 }}>
        {[
          { icon: "notifications-outline" as const, label: "مركز الإشعارات", onPress: () => router.push("/notifications") },
          { icon: "headset-outline" as const, label: "فتح تذكرة دعم فني", onPress: () => router.push("/support") },
          { icon: "chatbubble-ellipses-outline" as const, label: "تواصل مع حُلول", onPress: () => router.push("/contact") },
          { icon: "sparkles-outline" as const, label: "المساعد الذكي", onPress: () => router.push("/assistant") }
        ].map((item) => (
          <Pressable key={item.label} onPress={item.onPress} style={{ flexDirection: "row-reverse", alignItems: "center", gap: 10, paddingVertical: 12 }}>
            <Ionicons name={item.icon} size={19} color={C.primary} />
            <Text style={{ color: C.text, fontSize: 12, flex: 1, textAlign: "right" }}>{item.label}</Text>
            <Ionicons name="chevron-back" size={16} color={C.muted} />
          </Pressable>
        ))}
      </Card>

      <SectionTitle title="الخصوصية والتطبيق" />
      <Card style={{ gap: 5 }}>
        {[
          { icon: "shield-checkmark-outline" as const, label: "سياسة الخصوصية", onPress: openPrivacy },
          { icon: "trash-outline" as const, label: "طلب حذف الحساب والبيانات", onPress: requestAccountDeletion }
        ].map((item) => (
          <Pressable key={item.label} accessibilityRole="button" onPress={item.onPress} style={{ flexDirection: "row-reverse", alignItems: "center", gap: 10, paddingVertical: 12 }}>
            <Ionicons name={item.icon} size={19} color={C.primary} />
            <Text style={{ color: C.text, fontSize: 12, flex: 1, textAlign: "right" }}>{item.label}</Text>
            <Ionicons name="chevron-back" size={16} color={C.muted} />
          </Pressable>
        ))}
        <Text style={{ color: C.muted, fontSize: 10, textAlign: "center", paddingTop: 6 }}>حُلول للتقنية · الإصدار {Constants.expoConfig?.version || "1.0.0"}</Text>
      </Card>

      {error ? <ErrorBox message={error} /> : null}
      {notice ? <Text style={{ color: C.success, fontSize: 11, textAlign: "center" }}>{notice}</Text> : null}
      <Button title="تسجيل الخروج" variant="danger" onPress={exit} icon="log-out-outline" />
    </Screen>
  );
}
