# Attivazione CloudKit

Il file `GardenOps/GardenOps.entitlements` è già predisposto con il container:

`iCloud.com.gardenops.manager`

Al 21 giugno 2026 il team configurato in Xcode è un **Personal Team**. Il servizio di provisioning Apple ha rifiutato la capability con il messaggio:

> Personal development teams do not support the iCloud capability.

Per completare l’attivazione:

1. Iscrivere l’Apple ID all’Apple Developer Program.
2. In Xcode selezionare il target GardenOps.
3. Aprire **Signing & Capabilities** e scegliere il team a pagamento.
4. Aggiungere la capability **iCloud**.
5. Selezionare **CloudKit** e il container `iCloud.com.gardenops.manager`.
6. Impostare `GardenOps/GardenOps.entitlements` come Code Signing Entitlements per Debug e Release.
7. Eseguire l’app su iPhone e iPad con lo stesso account iCloud.

Il codice SwiftData usa temporaneamente `cloudKitDatabase: .none` per evitare errori di avvio. Prima di riattivare `cloudKitDatabase: .automatic`, lo schema deve essere reso compatibile con CloudKit: relazioni opzionali con inverse definite, attributi opzionali o con default, e nessun vincolo `.unique`.
