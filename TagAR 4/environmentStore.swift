//
//  environmentStore.swift
//  TagAR 4
//
//  Created by Ashwat on 10/06/2022.
//

import Foundation
import SwiftUI

class environmentStore: ObservableObject {
    @Published var environments: [StoredGame] = []
    
    private static func fileURL() throws -> URL {
        try FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: false).appendingPathComponent("environments.data")
    }
    
    static func load(completion: @escaping (Result<[StoredGame], Error>)->Void) {
        do {
            let fileURL = try fileURL()
            guard let file = try? FileHandle(forReadingFrom: fileURL) else {
                DispatchQueue.main.async {
                    completion(.success([]))
                }
                return
            }
            let LoadedEnvironments = try JSONDecoder().decode([StoredGame].self, from: file.availableData)
            DispatchQueue.main.async {
                completion(.success(LoadedEnvironments))
            }
        } catch {
            DispatchQueue.main.async {
                completion(.failure(error))
            }
        }
    }
    
    static func save(envs: [StoredGame], completion: @escaping (Result<Int, Error>)->Void) {
        DispatchQueue.global(qos: .background).async {
            do {
                let data = try JSONEncoder().encode(envs)
                let outfile = try fileURL()
                try data.write(to: outfile)
                DispatchQueue.main.async {
                    completion(.success(envs.count))
                }
            } catch {
                DispatchQueue.main.async {
                    completion(.failure(error))
                }
            }
            
        }
    }
}
