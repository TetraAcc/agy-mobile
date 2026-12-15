#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <cstdint>
#include <memory>
#include <string>

#include "win32_window.h"

// A window that hosts a Flutter view and native desktop window/drag bridge.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  FlutterWindow(const flutter::DartProject& project, bool launch_as_capsule = false);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void SetupDesktopChannel();
  void ApplyCapsuleStyle(bool enabled, int logical_w, int logical_h,
                         bool has_pos, int logical_x, int logical_y,
                         bool show_window = true);
  void ResizeWindowLogical(int logical_w, int logical_h, bool clamp_to_workarea,
                           const std::string& shape = "horizontal_pill");
  void SetBoundsLogical(int logical_x, int logical_y, int logical_w, int logical_h);
  void SetAlwaysOnTopNative(bool enabled);
  void ApplyCapsuleRegion(int phys_w, int phys_h, const std::string& shape);
  void NotifyCapsuleDockEdge();
  void UpdateCapsuleAnchor();
  void EnsureAuraWindow();
  void DestroyAuraWindow();
  void UpdateAuraWindowVisual();
  void StartCapsuleTransition(bool awake, int target_logical_w,
                              int target_logical_h, const std::string& shape);
  void StepCapsuleTransition();
  void PollCapsuleProximity();
  flutter::EncodableMap BuildWindowStateMap() const;

  flutter::DartProject project_;
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> desktop_channel_;

  HWND aura_hwnd_ = nullptr;
  bool launched_as_capsule_ = false;
  bool is_capsule_mode_ = false;
  bool capsule_awake_ = false;
  bool capsule_animating_ = false;
  bool capsule_anim_target_awake_ = false;
  bool allow_capsule_resize_ = false;
  bool is_dragging_capsule_ = false;
  bool always_on_top_ = false;
  bool intercept_close_ = false;
  bool has_saved_full_rect_ = false;
  bool has_capsule_anchor_ = false;
  bool last_capsule_hovered_ = false;
  bool last_capsule_magnetic_ = false;
  int capsule_phys_w_ = 0;
  int capsule_phys_h_ = 0;
  int capsule_anchor_cx_ = 0;
  int capsule_anchor_cy_ = 0;
  int capsule_anim_from_w_ = 0;
  int capsule_anim_from_h_ = 0;
  int capsule_anim_to_w_ = 0;
  int capsule_anim_to_h_ = 0;
  uint64_t capsule_anim_start_ms_ = 0;
  uint32_t capsule_anim_duration_ms_ = 280;
  double capsule_anim_progress_ = 0.0;
  std::string capsule_dock_edge_ = "top";
  std::string capsule_shape_ = "horizontal_pill";
  std::string capsule_aura_alert_ = "none";
  uint64_t capsule_aura_alert_since_ms_ = 0;
  POINT capsule_drag_start_cursor_{0, 0};
  RECT capsule_drag_start_rect_{0, 0, 0, 0};
  RECT saved_full_rect_{0, 0, 0, 0};
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
