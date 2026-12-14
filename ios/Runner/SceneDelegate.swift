import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {

}

/// The app's root view (see Main.storyboard).
///
/// Until Flutter draws its first frame, iOS shows the green launch screen
/// here. Flutter's default style would turn the status bar dark over that
/// green for a moment, so it stays white until Flutter is on screen and
/// chooses its own.
class MainViewController: FlutterViewController {
  override func viewDidLoad() {
    super.viewDidLoad()
    setFlutterViewDidRenderCallback { [weak self] in
      self?.setNeedsStatusBarAppearanceUpdate()
    }
  }

  override var preferredStatusBarStyle: UIStatusBarStyle {
    isDisplayingFlutterUI ? super.preferredStatusBarStyle : .lightContent
  }
}
