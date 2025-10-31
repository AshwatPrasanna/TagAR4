//
//  ViewController.swift
//  TagAR 4
//
//  Created by Ashwat on 24/01/2022.
//

import UIKit
import SpriteKit
import ARKit
import Combine
import StoreKit

import AVFoundation
import AVKit


struct ARData {
    var worldMap: ARWorldMap?
}

extension ARData: Codable {
    enum CodingKeys: String, CodingKey {
        case worldMap
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        let worldMapData = try container.decode(Data.self, forKey: .worldMap)
        worldMap = try NSKeyedUnarchiver.unarchivedObject(ofClass: ARWorldMap.self, from: worldMapData)
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        
        if let worldMap = worldMap {
            let colorData = try NSKeyedArchiver.archivedData(withRootObject: worldMap, requiringSecureCoding: true)
            try container.encode(colorData, forKey: .worldMap)
        }
    }
}

struct StoredGame: Codable {
    var transformsAndText: [[[Float]]:String]? = [:]
    var transformsAndColors: [[[Float]]:[CGFloat]]? = [:]
    var name: String? = ""
}

class tag {
    
    var sprite: SKShapeNode!
    var label: SKLabelNode!
    var listIndex: Int!
    var anchorTransform: simd_float4x4!
    var color: UIColor!
    
    init(skNode: SKShapeNode, text: String?, index: Int, inColor: UIColor, AnchorTransform: simd_float4x4) {
        
        listIndex = index
        
        sprite = skNode
        sprite.fillColor = inColor
        sprite.strokeColor = UIColor.white
        sprite.name = String(listIndex)
        
        anchorTransform = AnchorTransform
        color = inColor
        
        
        label = SKLabelNode(text: text) // text entered
        label.name = "label"
        
        label.numberOfLines = 0
        label.fontSize = 10
        label.fontColor = .white
        label.preferredMaxLayoutWidth = 200
        label.fontName = "Baskerville-Bold"
        
        label.position = sprite.position // position reset
        
        label.position.y -= 22 // Constant subtraction. Can only be done after position reset
        label.position.y -= label.frame.height / lineHeightConstant // can only be done after text is entered, and constant is subtracted
    }
}

var supportedIdentifiers = [UUID]()
var reloadedIdentifiers = [UUID:String]()
var reloadedIdentifiersColors = [UUID:UIColor]()

var tagColor = UIColor(red: 0.258, green: 0.36, blue: 0.8, alpha: 1.0)

let lineHeightConstant = 1.08 // varies according to the font

var interPageDataShuttle_String: String?
var interPageDataShuttle_Color: UIColor?
//var interPageDataShuttle_LoadedGame: LoadedGame?

class ViewController: UIViewController, ARSKViewDelegate, ARCoachingOverlayViewDelegate, ARSessionDelegate, UIColorPickerViewControllerDelegate {
    
    @IBOutlet var tutorial: UIButton!
    @IBOutlet var controlPanel: UIView!
    private var store = environmentStore()
    
    let context = (UIApplication.shared.delegate as! AppDelegate).persistentContainer.viewContext
    
    var needsToReAddObjects = false
    var gameToLoad: StoredGame?
    
    
    // for now, nodes will be stored in userdefaults.
    
    @IBOutlet var sceneView: ARSKView!
    
    var tags = [tag]()
    
    var coachingOverlay: ARCoachingOverlayView?
    
    lazy var mapSaveURL: URL = {
        do {
            return try FileManager.default
                .url(for: .documentDirectory,
                     in: .userDomainMask,
                     appropriateFor: nil,
                     create: true)
                .appendingPathComponent("map.arexperience")
        } catch {
            fatalError("Can't get file save URL: \(error.localizedDescription)")
        }
    }()
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        // Set the view's delegate
        sceneView.delegate = self
        
        // Hide statistics such as fps and node count
        sceneView.showsFPS = false
        sceneView.showsNodeCount = false
        
        // Load the SKScene from 'Scene.sks'
        if let scene = SKScene(fileNamed: "Scene") {
            sceneView.presentScene(scene)
        }
        
        sceneView.session.delegate = self
        
        tutorial.imageView?.contentMode = .scaleAspectFill

        
        
        
        // Create a session configuration
        let configuration = ARWorldTrackingConfiguration()
        configuration.environmentTexturing = .automatic
        configuration.isLightEstimationEnabled = true
        configuration.worldAlignment = .gravityAndHeading
        
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            configuration.frameSemantics.insert(.personSegmentationWithDepth)
        } else {
            print("People occlusion is not supported on this device!")
        }
        
        // Run the view's session
        sceneView.session.run(configuration)
        
        addCoaching()
    }
    
    func setDataShuttle(with string: String) {
        interPageDataShuttle_String = string
    }
    
//    func setDataShuttle(loadedGame: LoadedGame) {
//        interPageDataShuttle_LoadedGame = loadedGame
//    }
    
    func readDataShuttle_String() -> String? {
        let copy = interPageDataShuttle_String
        interPageDataShuttle_String = nil
        return copy
    }
    func readDataShuttle_Color() -> UIColor? {
        let copy = interPageDataShuttle_Color
        interPageDataShuttle_Color = nil
        return copy
    }
    func setDataShuttle_Color(with colorX: UIColor) {
        interPageDataShuttle_Color = colorX
    }
    
//    func readDataShuttle_LoadedGame() -> LoadedGame? {
//        let copy = interPageDataShuttle_LoadedGame
//        interPageDataShuttle_LoadedGame = nil
//        return copy
//    }
    
    
    // MARK: Add node for anchor
    
    func view(_ view: ARSKView, nodeFor anchor: ARAnchor) -> SKNode? {
        
        guard !(coachingOverlay?.isActive ?? false) else { return nil }
        
        if supportedIdentifiers.contains(anchor.identifier) {
            
            return generateNode(text: readDataShuttle_String()!, inColor: readDataShuttle_Color()!, anchorTransform: anchor.transform)
            
        } else if let text = reloadedIdentifiers[anchor.identifier] {
            
            return generateNode(text: text, inColor: reloadedIdentifiersColors[anchor.identifier]!, anchorTransform: anchor.transform)
            
        } else {
            return nil
        }
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        
        // Pause the view's session
        sceneView.session.pause()
    }
    
    // MARK: Generate Node
    
    func generateNode(text: String, inColor: UIColor, anchorTransform: simd_float4x4) -> SKNode {
        let itemTag = tag(skNode: SKShapeNode(circleOfRadius: 8), text: text, index: tags.count, inColor: inColor, AnchorTransform: anchorTransform)
        
        tags.append(itemTag)
        
        let groupNode = SKNode()
        
        groupNode.addChild(itemTag.label)
        groupNode.addChild(itemTag.sprite)
        
        return groupNode
    }
    
    override func viewDidAppear(_ animated: Bool) {
        // Check if this is the user's first time
        
        if UserDefaults.standard.value(forKey: "HasDoneBefore") == nil {
            playTut()
        }
    }
    
    // MARK: Touches Began
    
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        
        guard !(coachingOverlay?.isActive ?? false) else { return }
        
        let location = touches.first!.location(in: sceneView.scene!)
        
        let objectsTapped = sceneView.scene?.nodes(at: location) ?? []
        
        var objectToRemove: SKNode?
        
        for element in objectsTapped {
            if element.name != "crosshairs" {
                objectToRemove = element
                break
            }
        }
        
        if let realObjectToRemove = objectToRemove {
            print(realObjectToRemove)
            
            // make the groupnode is removed from the scene
            realObjectToRemove.parent?.removeFromParent()

            // the tag is still present in the list
            
            // make sure that there is some identification that this is deleted, so this need not be saved when saving the scene.
            realObjectToRemove.name = "Deleted"
            realObjectToRemove.parent?.name = "Deleted"
            
        } else {
            
            let alertController = UIAlertController(title: "Enter Text", message: "Add a Note?", preferredStyle: .alert)
            
            // adding the text field
            alertController.addTextField { field in
                field.placeholder = "Information for the tag..."
                field.returnKeyType = .done
                field.autocorrectionType = .yes
                field.keyboardType = .default
                field.isSecureTextEntry = false
            }
            
            // adding the buttons
            alertController.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
            alertController.addAction(UIAlertAction(title: "Add", style: .default, handler: { [self] _ in
                
                // read textfield
                guard let fields = alertController.textFields, fields.count == 1 else { return }
                guard let text = fields.first?.text else { return }
                
                setDataShuttle(with: text)
                setDataShuttle_Color(with: tagColor)
                (sceneView.scene as! Scene).addAnchorForTag()
            }))
            alertController.addAction(UIAlertAction(title: "No Note", style: .default, handler: { [self] _ in
                setDataShuttle(with: "")
                setDataShuttle_Color(with: tagColor)
                (sceneView.scene as! Scene).addAnchorForTag()
            }))
            
            present(alertController, animated: true)
        }
    }
    
    // MARK: Coaching Overlay Functions
    
    func coachingOverlayViewWillActivate(_ coachingOverlayView: ARCoachingOverlayView) {
        sceneView.scene?.childNode(withName: "crosshairs")?.isHidden = true
        
        for sview in (controlPanel.subviews + [tutorial]) {
            UIView.transition(with: sview!, duration: 0.6, options: .transitionCrossDissolve) {
                sview!.alpha = 0.0
            }
        }
        
    }
    
    func coachingOverlayViewDidDeactivate(_ coachingOverlayView: ARCoachingOverlayView) {
        sceneView.scene?.childNode(withName: "crosshairs")?.isHidden = false
        
        for sview in (controlPanel.subviews + [tutorial]) {
            UIView.transition(with: sview!, duration: 0.6, options: .transitionCrossDissolve) {
                sview!.alpha = 1.0
            }
        }
        
        
        
        if needsToReAddObjects {
            
//            needsToReAddObjects = false
            
            // read shuttle
            // set tags
            // add anchors, as seen below
            
            
            needsToReAddObjects = false
            
//            guard let game = readDataShuttle_LoadedGame() else { return }
            
            let transforms = gameToLoad!.transformsAndText!.keys // List of locations
            
            
            for transform in transforms {
                let newAnchor = ARAnchor(transform: SIMD4x4fromArray(array: transform))
               
                reloadedIdentifiers[newAnchor.identifier] = gameToLoad!.transformsAndText![transform]
                reloadedIdentifiersColors[newAnchor.identifier] = numberToColor(gameToLoad!.transformsAndColors![transform]!)
                sceneView.session.add(anchor: newAnchor)
                print("Adding an object")
            }
            print("I tried")
            
            
            
            
//        OLD:
//            let anchorTransformsAsFloats = UserDefaults.standard.value(forKey: "AnchorTransformsAsFloats") as? [[Float]]
//            let anchorTransforms = anchorTransformsAsFloats.map { array in
//                return SIMD4x4fromArray(array: array)
//            }
//            
//            for tag in tags {
//                let newAnchor = ARAnchor(transform: tag.anchorTransform)
//                
//                reloadedIdentifiers[newAnchor.identifier] = tag.label.text
//                sceneView.session.add(anchor: newAnchor)
//            }
//            
//            needsToReAddObjects = false
        }
    }
    
    func addCoaching() {
        
        guard coachingOverlay == nil else { return }
        
        coachingOverlay = ARCoachingOverlayView(frame: self.view.frame)
        
        coachingOverlay!.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        
        self.view.addSubview(coachingOverlay!)
        
        coachingOverlay?.center = self.view.center
        
        coachingOverlay!.goal = .tracking
        
        coachingOverlay!.session = sceneView.session
        
        coachingOverlay!.delegate = self
        
        coachingOverlay!.activatesAutomatically = true
    }
    
    // MARK: Delegate Functions
    
    func session(_ session: ARSession, didFailWithError error: Error) {
        // Present an error message to the user
        
    }
    
    func sessionWasInterrupted(_ session: ARSession) {
        // Inform the user that the session has been interrupted, for example, by presenting an overlay
        
    }
    
    func sessionInterruptionEnded(_ session: ARSession) {
        // Reset tracking and/or remove existing anchors if consistent tracking is required
        
    }
    
    // MARK: Button Actions
    
    var mapDataFromFile: Data? {
        return try? Data(contentsOf: mapSaveURL)
    }
    
    @IBAction func Save(_ sender: UIButton) {
        
        guard !(coachingOverlay?.isActive ?? false) else { return }
//        UserDefaults.standard.set([[5.0, 4.9], [0.2, 34.9]] as Any, forKey: "transformTest171")
        
        var tagsToSave: [[[Float]]:String] = [:]
        var tagsToSaveCol: [[[Float]]:[CGFloat]] = [:]

        // saving the world map
        sceneView.session.getCurrentWorldMap { worldMap, error in
            if let map = worldMap {
                do {
                    let data = try NSKeyedArchiver.archivedData(withRootObject: map, requiringSecureCoding: true)
                    try data.write(to: self.mapSaveURL, options: [.atomic])
                    print("Saved worldmap")
                    
                } catch {
                    fatalError("Can't save map: \(error.localizedDescription)")
                }
            } else {
                print("There was an error")
                print(error?.localizedDescription ?? "No description")
            }
        }
        
        // save the list of tags, after removing the deleted ones
        
        
        tags = tags.filter { tag in
            if let parent = tag.sprite.parent {
                return parent.name != "Deleted"
            }
            
            return true
        }
        
        //---------------------------------------------------
        
        for tag in tags {
            tagsToSave[tag.anchorTransform.asArray()] = tag.label.text
            tagsToSaveCol[tag.anchorTransform.asArray()] = tag.color.numberVersion
        }
        
        
        
        
        // Making the Game object, to save
        
        let game = StoredGame(transformsAndText: tagsToSave, transformsAndColors: tagsToSaveCol, name: "LastEnvironment")
        
        if let encoded = try? JSONEncoder().encode(game) {
            UserDefaults.standard.set(encoded, forKey: "LastGame")
        }
//        store.environments.append(game)
//
//        environmentStore.save(envs: store.environments) { result in
//            if case .failure(let error) = result {
//                fatalError(error.localizedDescription)
//            }
//        }
    }
    
    @IBAction func Load(_ sender: UIButton) {
        guard !(coachingOverlay?.isActive ?? false) else { return }
        
//        environmentStore.load { result in
//            switch result {
//                case .failure(let error):
//                    print(error)
//                case .success(let env):
//                    print("Successfully retrieved environment")
//                    
//                    let env = env.first!
//                    
//                    for (key, val) in env.transformsAndText! {
//                        print(key, val)
//                    }
//            }
//        }
        
        guard let data = UserDefaults.standard.object(forKey: "LastGame") as? Data else {
            print("Could not retrieve data"); return
        }
        
        guard let game = try? JSONDecoder().decode(StoredGame.self, from: data) else {
            print("Could not decode game"); return
        }
        
        print("Successfully decoded Game")
        
        let worldMap: ARWorldMap = {
            guard let data = mapDataFromFile
                else { fatalError("Could not retrieve worldmap data") }
            do {
                guard let worldMap = try NSKeyedUnarchiver.unarchivedObject(ofClass: ARWorldMap.self, from: data)
                    else { fatalError("No ARWorldMap in archive") }
                print("Success! We got the worldmpa")
                return worldMap
            } catch {
                fatalError("Can't unarchive ARWorldMap from file data: \(error)")
            }
        }()
        
        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal, .vertical]
        configuration.environmentTexturing = .automatic
        
        needsToReAddObjects = true
        gameToLoad = game
        
        configuration.initialWorldMap = worldMap
        sceneView.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
    }
    

    @IBAction func swipeUp(_ sender: Any) {
        for sview in (controlPanel.subviews + [tutorial]) {
            UIView.transition(with: sview!, duration: 0.6, options: .transitionCrossDissolve) {
                sview!.isHidden = false
            }
        }
        
        sceneView.scene?.childNode(withName: "crosshairs")?.isHidden = false
    }
    @IBAction func swipeDown(_ sender: Any) {
        for sview in (controlPanel.subviews + [tutorial]) {
            UIView.transition(with: sview!, duration: 0.6, options: .transitionCrossDissolve) {
                sview!.alpha = 0.0
            }
        }
        
        for sview in (controlPanel.subviews + [tutorial]) {
            sview!.isHidden = true
            sview!.alpha = 1.0
        }
        
        sceneView.scene?.childNode(withName: "crosshairs")?.isHidden = true
    }
    
    @IBAction func openColors(_ sender: Any) {
        guard !(coachingOverlay?.isActive ?? false) else { return }
        
        if #available(iOS 14.0, *) {
            let colorVC = UIColorPickerViewController()
            colorVC.delegate = self
            present(colorVC, animated: true)
            
        } else {
            let alertC = UIAlertController(title: "Error", message: "This feature is not available on your iOS version.", preferredStyle: .alert)
            alertC.addAction(UIAlertAction(title: "Okay!", style: .cancel))
            present(alertC, animated: true)
        }
    }
    
    @available(iOS 14.0, *)
    func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) {
        tagColor = viewController.selectedColor
    }
    
    
    @IBAction func TakePic(_ sender: Any) {
        guard !(coachingOverlay?.isActive ?? false) else { return }
        
        guard let image = sceneView.screenshot() else { return }
        ImageHandler().write(image: image)
    }
    
    @IBAction func PlayTutorial(_ sender: Any) {
        playTut()
    }
    
    func playTut() {
        let player = AVPlayer(url: URL(fileURLWithPath: Bundle.main.path(forResource: "Tutorial", ofType: "mov")!))
        let pvc = AVPlayerViewController()
        pvc.player = player
        pvc.modalPresentationStyle = .overCurrentContext
        present(pvc, animated: true)
        UserDefaults.standard.set(true, forKey: "HasDoneBefore")
    }
    
}


class ImageHandler: NSObject {
    func write(image: UIImage) {
        UIImageWriteToSavedPhotosAlbum(image, self, nil, nil)
    }
    
    @objc func saveCompleted(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer) {
//        if error != nil {
//            let alert = UIAlertController(title: "Error", message: "Couldn't save image to Photos: " + String(error!.localizedDescription) + " Ensure you have enabled access to Photos in Settings", preferredStyle: .alert)
//            alert.addAction(UIAlertAction(title: "OK", style: .default))
//            present(alert, animated: true)
//        }
        if error != nil {
            print(error?.localizedDescription ?? "ERROR HAPPENED WHEN SAVING")
        }
    }
}


















extension simd_float4x4 {
    
    func asArray() -> [[Float]] {
        var finalArray = [[Float]]() // Column 0 - 4 elements, Column 1 - 4 elements, etc.
        
        finalArray.append([columns.0.x, columns.0.y, columns.0.z, columns.0.w])
        finalArray.append([columns.1.x, columns.1.y, columns.1.z, columns.1.w])
        finalArray.append([columns.2.x, columns.2.y, columns.2.z, columns.2.w])
        finalArray.append([columns.3.x, columns.3.y, columns.3.z, columns.3.w])
        
        return finalArray
    }
}

func SIMD4x4fromArray(array: [[Float]]) -> simd_float4x4 {
    
    var columns: [SIMD4<Float>] = []
    
    for column in array {
        columns.append([column[0], column[1], column[2], column[3]])
    }
    
    return simd_float4x4(columns)
}

extension ViewController {
    
    func initializeWorldMap(worldMap: ARWorldMap) {
        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = []
        let options: ARSession.RunOptions = [.resetTracking, .removeExistingAnchors]
        configuration.initialWorldMap = worldMap
        
        sceneView.session.run(configuration, options: options)
    }
    
//    func fetchData() -> [LoadedGame] {
//        do {
//            var gameList = [LoadedGame]()
//            
//            let fetchedGames = try context.fetch(SavedGame.fetchRequest())
//            
//            guard !fetchedGames.isEmpty else { return [] }
//            
//            
//            for fetchedGame in fetchedGames {
//                
//                var tagsSoFar = [tag]()
//                
//                if fetchedGame.tags != nil {
//                    
//                    for rawAnchor in fetchedGame.tags!.keys {
//                        tagsSoFar.append(tag(skNode: SKShapeNode(), text: fetchedGame.tags![rawAnchor], index: tagsSoFar.count, AnchorTransform: SIMD4x4fromArray(array: rawAnchor)))
//                    }
//                    
//                    gameList.append(LoadedGame(tags: tagsSoFar, name: fetchedGame.name ?? "", worldMap: fetchedGame.worldMap))
//                    
//                }
//            }
//            
//            return gameList
//            
//        } catch {
//            return []
//        }
//    }
}

extension UIView {
    func screenshot() -> UIImage? {
        let bounds = self.bounds
        UIGraphicsBeginImageContextWithOptions(bounds.size, true, UIScreen.main.scale)
        self.drawHierarchy(in: bounds, afterScreenUpdates: true)
        let screenshot = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        
        guard screenshot != nil else {return nil}
        return screenshot
    }
}

extension UIColor {
    var numberVersion: [CGFloat] {
        return cgColor.components!
    }
}

func numberToColor(_ array: [CGFloat]) -> UIColor {
    let cg = CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: array)
    return UIColor(cgColor: cg!)
}
