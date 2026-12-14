const { AndroidConfig, withAndroidManifest } = require("expo/config-plugins");

// The screens lay out right-to-left themselves (row-reverse, textAlign right).
// On an Arabic phone Android would mirror them a second time, so turn that off.
module.exports = function withFixedLayoutDirection(config) {
  return withAndroidManifest(config, (result) => {
    const application = AndroidConfig.Manifest.getMainApplicationOrThrow(result.modResults);
    application.$["android:supportsRtl"] = "false";
    return result;
  });
};
