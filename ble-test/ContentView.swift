//
//  ContentView.swift
//  ble-test
//
//  Created by sql-hkr on 2025/08/08.
//

import SwiftUI
import CoreBluetooth

struct BLEDevice: Identifiable {
    let id = UUID()
    let peripheral: CBPeripheral
    let name: String
    let uuid: String
}

class BluetoothViewModel: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published var statusMessage = "Idle"
    @Published var devices: [BLEDevice] = []
    @Published var connectedPeripheral: CBPeripheral?
    @Published var receivedText = ""
    
    private var centralManager: CBCentralManager!
    private var writeCharacteristic: CBCharacteristic?
    
    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: nil)
    }
    
    // MARK: - CBCentralManagerDelegate
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            statusMessage = "Bluetooth ON - Ready to scan"
        default:
            statusMessage = "Bluetooth not available"
        }
    }
    
    func startScan() {
        devices.removeAll()
        statusMessage = "Scanning..."
        centralManager.scanForPeripherals(withServices: nil, options: nil)
    }
    
    func stopScan() {
        centralManager.stopScan()
        statusMessage = "Scan stopped"
    }
    
    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        let deviceName = peripheral.name ?? "Unknown"
        let uuidString = peripheral.identifier.uuidString
        
        if !devices.contains(where: { $0.peripheral.identifier == peripheral.identifier }) {
            let device = BLEDevice(peripheral: peripheral,
                                   name: deviceName,
                                   uuid: uuidString)
            devices.append(device)
        }
    }
    
    func connectToDevice(_ device: BLEDevice) {
        stopScan()
        connectedPeripheral = device.peripheral
        connectedPeripheral?.delegate = self
        centralManager.connect(device.peripheral, options: nil)
        statusMessage = "Connecting to \(device.name)..."
    }
    
    func centralManager(_ central: CBCentralManager,
                        didConnect peripheral: CBPeripheral) {
        statusMessage = "Connected to \(peripheral.name ?? "Unknown")"
        peripheral.discoverServices(nil)
    }
    
    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }
    
    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        guard let characteristics = service.characteristics else { return }
        for characteristic in characteristics {
            if characteristic.uuid == CBUUID(string: "FFE1") {
                writeCharacteristic = characteristic
                peripheral.setNotifyValue(true, for: characteristic)
                statusMessage = "Ready to communicate"
            }
        }
    }
    
    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        if let value = characteristic.value,
           let string = String(data: value, encoding: .utf8) {
            DispatchQueue.main.async {
                self.receivedText = string
            }
        }
    }
    
    func sendData(_ text: String) {
        if let characteristic = writeCharacteristic,
           let peripheral = connectedPeripheral {
            let data = text.data(using: .utf8)!
            peripheral.writeValue(data, for: characteristic, type: .withResponse)
        }
    }
    
    func disconnect() {
        if let peripheral = connectedPeripheral {
            centralManager.cancelPeripheralConnection(peripheral)
            connectedPeripheral = nil
            writeCharacteristic = nil
            statusMessage = "Disconnected"
        }
    }
}

struct ContentView: View {
    @StateObject private var vm = BluetoothViewModel()
    @State private var inputText = ""
    
    @State private var pos = 0.0
    
    var body: some View {
        NavigationView {
            VStack {
                Text(vm.statusMessage)
                    .font(.headline)
                    .padding()
                
                if vm.connectedPeripheral == nil {
                    List(vm.devices) { device in
                        if device.name != "Unknown" {
                            Button(action: {
                                vm.connectToDevice(device)
                            }) {
                                VStack(alignment: .leading) {
                                    Text(device.name)
                                        .font(.headline)
                                    Text(device.uuid)
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                            }
                        }
                    }
                    
                    HStack {
                        Button("Start Scan") {
                            vm.startScan()
                        }
                        .padding()
                        
                        Button("Stop Scan") {
                            vm.stopScan()
                        }
                        .padding()
                    }
                } else {
                    VStack(spacing: 20) {
                        Text("Connected to \(vm.connectedPeripheral?.name ?? "Unknown")")
                            .font(.headline)
                        Text("Received: \(vm.receivedText)")
                            .foregroundColor(.blue)
                        
                        HStack {
                            TextField("Enter text", text: $inputText)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                            Button("Send") {
                                vm.sendData(inputText)
                                inputText = ""
                            }
                        }
                        .padding()
                        
                        Slider(
                            value: $pos,
                            in: 0...100,
                        )
                        
                        Button("Disconnect") {
                            vm.disconnect()
                        }
                        .foregroundColor(.red)
                        .padding()
                    }
                }
            }
            .navigationTitle("BLE Scanner")
        }
        .navigationViewStyle(.stack)
    }
}

#Preview {
    ContentView()
}
