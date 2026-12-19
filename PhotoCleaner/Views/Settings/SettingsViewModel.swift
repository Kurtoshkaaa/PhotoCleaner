//
//  SettingsViewModel.swift
//  PhotoCleaner
//
//  Created by Alexey Kurto on 25.09.25.
//

import SwiftUI
import MessageUI
import DeviceKit
import Combine
import Photos

final class SettingsViewModel: NSObject, ObservableObject {
    
    /*
     MARK: - Properties
     */
    
    @Published
    var applicationVersionTitle: String = ""
    
    @Published
    var photoAccessTitle: String = ""
    
    let supportEmail = ReleaseConfiguration.supportEmail
    @Published var isMailUnavailable = false

    var shareTitle: String {
        guard
            let url = ReleaseConfiguration.storeURL
        else { return String(localized: "Try PhotoCleaner") }

        return String(localized: "Try PhotoCleaner: \(url.absoluteString)")
    }
    
    /*
     MARK: - Methods
     */

    /*
     MARK: - Life circle
     */
    
    override init() {
        super.init()
        
        setupApplicationVersionTitle()
        setupPhotoAccessTitle()
    }
    
    /*
     MARK: - Methods
     */
    
    func setupApplicationVersionTitle() {
        guard
            let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
            let buildNumber = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        else { return }
        
        let title = String(
            format: "%@ (%@)",
            version,
            buildNumber
        )
        
        applicationVersionTitle = title
    }
    
    func setupPhotoAccessTitle() {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized:
            photoAccessTitle = String(localized: "Full Access")
        case .limited:
            photoAccessTitle = String(localized: "Limited Access")
        case .denied, .restricted:
            photoAccessTitle = String(localized: "No Access")
        case .notDetermined:
            photoAccessTitle = String(localized: "Not Asked")
        @unknown default:
            photoAccessTitle = String(localized: "Unknown")
        }
    }
    
    func openURL(urlString: String) {
        guard
            let url = URL(string: urlString)
        else { return }
        
        UIApplication.shared.open(url)
    }
    
    func openApplicationSettings() {
        openURL(urlString: UIApplication.openSettingsURLString)
    }
    
    func showSupportMail() {
        guard
            MFMailComposeViewController.canSendMail(),
            let presenter = UIApplication.shared.topViewController
        else {
            isMailUnavailable = true
            return
        }

        let subject = String(localized: "Support request")
        var body: String = "\n\n"
        
        if
            let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
            let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        {
            body += String(localized: "App version: \(version) (\(build))") + "\n"
        }
        
        body += DeviceKit.Device.current.description + ", " + UIDevice.current.systemName + " " + UIDevice.current.systemVersion
        
        let mailViewController = MFMailComposeViewController()
        mailViewController.mailComposeDelegate = self
        mailViewController.setToRecipients([supportEmail])
        mailViewController.setSubject(subject)
        mailViewController.setMessageBody(body, isHTML: false)
        
        presenter.present(
            mailViewController,
            animated: true
        )
    }
}

/*
 MARK: - Extension
 */

extension SettingsViewModel: MFMailComposeViewControllerDelegate {
    func mailComposeController(
        _ controller: MFMailComposeViewController,
        didFinishWith result: MFMailComposeResult,
        error: Error?
    ) {
        controller.dismiss(
            animated: true,
            completion: nil
        )
    }
}
