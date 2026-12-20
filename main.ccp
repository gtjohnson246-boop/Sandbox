#include "raylib.h"
#include "raymath.h"
#include <cmath>

struct Hand {
    Vector3 offset;       // Local position controlled by mouse
    Vector3 worldPos;     // Actual 3D position in world
    float radius;         // Hitbox radius
    float bendAngle;      // Downward wrist bend angle (in degrees)
    bool isHitting;
};

int main() {
    const int screenWidth = 1280;
    const int screenHeight = 720;
    InitWindow(screenWidth, screenHeight, "C++ 3D Sandbox - Interactive Hand Physics");
    SetTargetFPS(60);
    DisableCursor();

    // Setup Camera
    Camera3D camera = { 0 };
    camera.position = (Vector3){ 0.0f, 2.0f, 5.0f };
    camera.target = (Vector3){ 0.0f, 2.0f, 0.0f };
    camera.up = (Vector3){ 0.0f, 1.0f, 0.0f };
    camera.fovy = 65.0f;
    camera.projection = CAMERA_PERSPECTIVE;

    // Player Physics
    float verticalVelocity = 0.0f;
    const float gravity = 18.0f;
    const float jumpForce = 7.5f;
    const float playerHeight = 2.0f;
    bool isGrounded = true;

    // Initialize Left & Right Hands with Hitboxes
    Hand leftHand  = { { -0.35f, -0.25f, 0.75f }, { 0 }, 0.14f, 0.0f, false };
    Hand rightHand = { {  0.35f, -0.25f, 0.75f }, { 0 }, 0.14f, 0.0f, false };
    
    // Track which hand is currently being controlled by the mouse (true = Right, false = Left)
    bool controllingRightHand = true;

    // Sandbox Target Dummy / Second Hand to test hand-on-hand slapping
    Hand dummyHand = { { 0.0f, 1.8f, -2.0f }, { 0.0f, 1.8f, -2.0f }, 0.16f, 0.0f, false };

    while (!WindowShouldClose()) {
        float dt = GetFrameTime();
        Vector2 mouseDelta = GetMouseDelta();

        Vector3 forward = Vector3Normalize(Vector3Subtract(camera.target, camera.position));
        Vector3 right = Vector3Normalize(Vector3CrossProduct(forward, camera.up));

        // 1. Hold RIGHT CLICK to rotate camera look; otherwise mouse moves the active hand!
        if (IsMouseButtonDown(MOUSE_BUTTON_RIGHT)) {
            float sensitivity = 0.003f;
            Matrix yaw = MatrixRotate(camera.up, -mouseDelta.x * sensitivity);
            forward = Vector3Transform(forward, yaw);

            float currentPitch = asinf(forward.y);
            float newPitch = Clamp(currentPitch - mouseDelta.y * sensitivity, -1.4f, 1.4f);
            Vector3 flatForward = Vector3Normalize((Vector3){ forward.x, 0.0f, forward.z });
            forward = Vector3Add(
                Vector3Scale(flatForward, cosf(newPitch)),
                Vector3Scale(camera.up, sinf(newPitch))
            );
        } else {
            // Control active hand with Mouse / Mousepad
            Hand* activeHand = controllingRightHand ? &rightHand : &leftHand;
            float handSpeed = 0.0035f;

            activeHand->offset.x += mouseDelta.x * handSpeed;
            activeHand->offset.y -= mouseDelta.y * handSpeed;

            // Scroll wheel or Left-Click thrusts the hand forward to strike
            float thrust = GetMouseWheelMove() * 0.15f;
            if (IsMouseButtonDown(MOUSE_BUTTON_LEFT)) {
                activeHand->offset.z = Lerp(activeHand->offset.z, 1.15f, 15.0f * dt);
            } else {
                activeHand->offset.z = Clamp(activeHand->offset.z + thrust, 0.5f, 1.2f);
                activeHand->offset.z = Lerp(activeHand->offset.z, 0.75f, 5.0f * dt);
            }

            // Keep hand within realistic reach
            activeHand->offset.x = Clamp(activeHand->offset.x, -0.8f, 0.8f);
            activeHand->offset.y = Clamp(activeHand->offset.y, -0.6f, 0.5f);
        }

        // Press E to switch active hand between Right and Left
        if (IsKeyPressed(KEY_E)) {
            controllingRightHand = !controllingRightHand;
        }

        // 2. Player Movement (WASD)
        Vector3 flatForward = Vector3Normalize((Vector3){ forward.x, 0.0f, forward.z });
        float moveSpeed = IsKeyDown(KEY_LEFT_SHIFT) ? 10.0f : 6.0f;
        Vector3 moveDir = { 0.0f, 0.0f, 0.0f };

        if (IsKeyDown(KEY_W)) moveDir = Vector3Add(moveDir, flatForward);
        if (IsKeyDown(KEY_S)) moveDir = Vector3Subtract(moveDir, flatForward);
        if (IsKeyDown(KEY_D)) moveDir = Vector3Add(moveDir, right);
        if (IsKeyDown(KEY_A)) moveDir = Vector3Subtract(moveDir, right);

        if (Vector3Length(moveDir) > 0.0f) {
            moveDir = Vector3Normalize(moveDir);
            camera.position = Vector3Add(camera.position, Vector3Scale(moveDir, moveSpeed * dt));
        }

        // 3. Jump & Gravity
        if (IsKeyPressed(KEY_SPACE) && isGrounded) {
            verticalVelocity = jumpForce;
            isGrounded = false;
        }
        verticalVelocity -= gravity * dt;
        camera.position.y += verticalVelocity * dt;

        if (camera.position.y <= playerHeight) {
            camera.position.y = playerHeight;
            verticalVelocity = 0.0f;
            isGrounded = true;
        }

        camera.position.x = Clamp(camera.position.x, -24.0f, 24.0f);
        camera.position.z = Clamp(camera.position.z, -24.0f, 24.0f);
        camera.target = Vector3Add(camera.position, forward);

        // 4. Calculate World Positions for Player Hands
        Vector3 camUp = Vector3CrossProduct(right, forward);

        auto UpdateHandWorldPos = [&](Hand& h) {
            Vector3 pos = camera.position;
            pos = Vector3Add(pos, Vector3Scale(forward, h.offset.z));
            pos = Vector3Add(pos, Vector3Scale(right, h.offset.x));
            pos = Vector3Add(pos, Vector3Scale(camUp, h.offset.y));
            h.worldPos = pos;
        };

        UpdateHandWorldPos(leftHand);
        UpdateHandWorldPos(rightHand);

        // 5. Instant Hitbox Contact & Downward Bend Physics
        // Check contact between Left Hand & Right Hand (clapping / hitting each other)
        if (CheckCollisionSpheres(leftHand.worldPos, leftHand.radius, rightHand.worldPos, rightHand.radius)) {
            leftHand.bendAngle = 45.0f;   // Both hands bend down on impact
            rightHand.bendAngle = 45.0f;
            
            // Push hands slightly apart so they don't clip through each other
            Vector3 pushDir = Vector3Normalize(Vector3Subtract(rightHand.offset, leftHand.offset));
            rightHand.offset = Vector3Add(rightHand.offset, Vector3Scale(pushDir, 0.04f));
            leftHand.offset = Vector3Subtract(leftHand.offset, Vector3Scale(pushDir, 0.04f));
        }

        // Check contact between Player Hands & Floating Test Hand
        if (CheckCollisionSpheres(rightHand.worldPos, rightHand.radius, dummyHand.worldPos, dummyHand.radius)) {
            rightHand.bendAngle = 45.0f;  // Striking hand bends down
            dummyHand.bendAngle = 55.0f;  // Hit hand also bends down
        }
        if (CheckCollisionSpheres(leftHand.worldPos, leftHand.radius, dummyHand.worldPos, dummyHand.radius)) {
            leftHand.bendAngle = 45.0f;
            dummyHand.bendAngle = 55.0f;
        }

        // Smoothly recover from downward bend
        leftHand.bendAngle  = Lerp(leftHand.bendAngle, 0.0f, 10.0f * dt);
        rightHand.bendAngle = Lerp(rightHand.bendAngle, 0.0f, 10.0f * dt);
        dummyHand.bendAngle = Lerp(dummyHand.bendAngle, 0.0f, 8.0f * dt);

        // Helper lambda to draw a hand with wrist rotation & hitbox
        auto DrawArticulatedHand = [&](const Hand& h, Color color, bool isActive) {
            // Calculate downward bend offset for the fingers/palm tip
            float bendRad = h.bendAngle * DEG2RAD;
            Vector3 palmDir = Vector3Subtract(forward, Vector3Scale(camUp, sinf(bendRad)));
            palmDir = Vector3Normalize(palmDir);

            Vector3 palmCenter = Vector3Add(h.worldPos, Vector3Scale(palmDir, 0.08f));

            // Wrist joint
            DrawSphere(h.worldPos, 0.07f, color);
            // Palm / Hand body that bends downward on contact
            DrawCylinderEx(h.worldPos, palmCenter, 0.08f, 0.11f, 8, color);
            DrawSphere(palmCenter, 0.10f, color);

            // Draw Hitbox wireframe (turns RED on contact!)
            Color hitboxColor = (h.bendAngle > 5.0f) ? RED : (isActive ? LIME : DARKGRAY);
            DrawSphereWires(h.worldPos, h.radius, 8, 8, hitboxColor);
        };

        // 6. Render Scene
        BeginDrawing();
        ClearBackground(SKYBLUE);

        BeginMode3D(camera);
            // Floor & Grid
            DrawPlane((Vector3){ 0.0f, 0.0f, 0.0f }, (Vector2){ 50.0f, 50.0f }, DARKGREEN);
            DrawGrid(50, 1.0f);

            // Perimeter Walls
            DrawCube((Vector3){ 0.0f, 2.5f, -25.0f }, 50.0f, 5.0f, 1.0f, GRAY);
            DrawCube((Vector3){ 0.0f, 2.5f, 25.0f }, 50.0f, 5.0f, 1.0f, GRAY);
            DrawCube((Vector3){ -25.0f, 2.5f, 0.0f }, 1.0f, 5.0f, 50.0f, GRAY);
            DrawCube((Vector3){ 25.0f, 2.5f, 0.0f }, 1.0f, 5.0f, 50.0f, GRAY);

            // Draw Target Dummy Hand in front of spawn to test hitting/bending
            DrawArticulatedHand(dummyHand, ORANGE, false);

            // Draw Player Left & Right Hands
            Color skinColor = (Color){ 235, 185, 145, 255 };
            DrawArticulatedHand(leftHand, skinColor, !controllingRightHand);
            DrawArticulatedHand(rightHand, skinColor, controllingRightHand);

        EndMode3D();

        // UI Controls Guide
        DrawText("Mouse Move: Move Active Hand | LMB: Thrust/Hit | E: Switch Left/Right Hand", 15, 15, 20, BLACK);
        DrawText("Hold RMB + Mouse: Look Around | WASD: Walk | Space: Jump", 15, 42, 20, DARKGRAY);
        DrawText(controllingRightHand ? "Active Hand: RIGHT (Green Hitbox)" : "Active Hand: LEFT (Green Hitbox)", 15, 75, 20, DARKGREEN);

        EndDrawing();
    }

    CloseWindow();
    return 0;
}
