#!/bin/bash

# OpenMessaging Benchmark - Environment Setup Script
# This script sets up the environment, installs dependencies, and builds OMB binaries

set -e  # Exit on any error

echo "=========================================="
echo "OpenMessaging Benchmark - Environment Setup"
echo "=========================================="

# === 1. Dependency Checking and Installation ===

# Detect platform and set package manager
detect_package_manager() {
    if command -v apt-get &> /dev/null; then
        echo "apt"
    elif command -v yum &> /dev/null; then
        echo "yum"
    elif command -v dnf &> /dev/null; then
        echo "dnf"
    else
        echo "unknown"
    fi
}

PACKAGE_MANAGER=$(detect_package_manager)
echo "Detected package manager: $PACKAGE_MANAGER"

if [ "$PACKAGE_MANAGER" = "unknown" ]; then
    echo "ERROR: Unsupported package manager. Please install dependencies manually."
    exit 1
fi

# Function to install packages based on detected package manager
install_package() {
    local package_name=$1
    local package_display_name=$2
    
    if [ "$PACKAGE_MANAGER" = "apt" ]; then
        sudo apt-get update
        sudo apt-get install -y "$package_name"
    elif [ "$PACKAGE_MANAGER" = "yum" ]; then
        sudo yum install -y "$package_name"
    elif [ "$PACKAGE_MANAGER" = "dnf" ]; then
        sudo dnf install -y "$package_name"
    fi
}

echo "Checking Java..."
if ! command -v java &> /dev/null; then
    echo "Java not found. Installing OpenJDK."
    if [ "$PACKAGE_MANAGER" = "apt" ]; then
        install_package "openjdk-17-jre-headless" "OpenJDK 17"
    elif [ "$PACKAGE_MANAGER" = "yum" ] || [ "$PACKAGE_MANAGER" = "dnf" ]; then
        install_package "java-17-openjdk-headless" "OpenJDK 17"
    fi
else
    echo "Java found: $(java -version 2>&1 | head -1)"
fi

echo "Checking Git..."
if ! command -v git &> /dev/null; then
    echo "Git not found. Installing."
    install_package "git" "Git"
else
    echo "Git found: $(git --version)"
fi

echo "Checking and upgrading Maven if needed..."

# Function to check and upgrade Maven if needed
check_and_upgrade_maven() {
    echo "Checking Maven version..."
    if command -v mvn &> /dev/null; then
        local maven_version=$(mvn --version 2>/dev/null | head -1 | grep -o 'Apache Maven [0-9.]*' | cut -d' ' -f3)
        echo "Current Maven version: $maven_version"
        
        # Check if version meets OMB requirements (3.8.6+)
        if [[ "$maven_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
            local major=$(echo "$maven_version" | cut -d. -f1)
            local minor=$(echo "$maven_version" | cut -d. -f2)
            local patch=$(echo "$maven_version" | cut -d. -f3)
            
            if [ "$major" -eq 3 ] && [ "$minor" -ge 8 ] && [ "$patch" -ge 6 ]; then
                echo "Maven version $maven_version meets OMB requirements (3.8.6+)"
                return 0
            fi
        fi
    fi
    
    echo "Maven needs to be upgraded to meet OMB requirements (3.8.6+)"
    return 1
}

if ! check_and_upgrade_maven; then
    echo "Upgrading Maven to 3.9.6..."
    
    # Remove old Maven if exists
    if command -v mvn &> /dev/null; then
        if [ "$PACKAGE_MANAGER" = "yum" ] || [ "$PACKAGE_MANAGER" = "dnf" ]; then
            sudo yum remove -y maven
        elif [ "$PACKAGE_MANAGER" = "apt" ]; then
            sudo apt-get remove -y maven
        fi
    fi
    
    # Download and install Maven 3.9.6
    cd /tmp
    echo "Downloading Maven 3.9.6..."
    wget https://archive.apache.org/dist/maven/maven-3/3.9.6/binaries/apache-maven-3.9.6-bin.tar.gz
    
    echo "Installing Maven 3.9.6..."
    sudo tar -xzf apache-maven-3.9.6-bin.tar.gz -C /opt
    
    # Set up environment variables
    echo 'export M2_HOME=/opt/apache-maven-3.9.6' | sudo tee -a /etc/profile.d/maven.sh
    echo 'export PATH=$M2_HOME/bin:$PATH' | sudo tee -a /etc/profile.d/maven.sh
    
    # Create symlinks
    sudo ln -sf /opt/apache-maven-3.9.6/bin/mvn /usr/local/bin/mvn
    sudo ln -sf /opt/apache-maven-3.9.6/bin/mvnw /usr/local/bin/mvnw
    
    # Clean up
    rm apache-maven-3.9.6-bin.tar.gz
    cd /home/ec2-user/omb
    
    # Source the profile
    source /etc/profile.d/maven.sh
    
    echo "Maven 3.9.6 installed successfully"
else
    echo "Maven version is already compatible"
fi

echo "Checking curl..."
if ! command -v curl &> /dev/null; then
    echo "curl not found. Installing."
    install_package "curl" "curl"
else
    echo "curl found: $(curl --version | head -1)"
fi

echo "All dependencies checked and installed."

# === 2. OMB Repository Setup ===

echo ""
echo "Setting up OMB repository..."

if [ ! -d "benchmark" ]; then
    echo "Cloning OpenMessaging Benchmark repository..."
    
    # Try HTTPS first, if it fails, provide instructions
    if git clone https://github.com/openmessaging/benchmark.git; then
        echo "Repository cloned successfully using HTTPS"
    else
        echo ""
        echo "Repository cloning failed!!"
        echo ""
        exit 1
    fi
else
    echo "OMB repository already exists. Updating..."
    cd benchmark
    git pull origin master
    cd ..
fi

# === 3. Build OMB Binaries ===

cd benchmark
echo "Building OMB binaries (this may take several minutes)..."
echo "Note: Using -Dlicense.skip=true to bypass license header checks..."
source /etc/profile.d/maven.sh
mvn clean install -DskipTests -Dlicense.skip=true

echo ""
echo "=========================================="
echo "Environment setup completed successfully!"
echo "=========================================="
echo ""
echo "Next steps:"
echo "1. Configure your Confluent Cloud credentials"
echo "2. Run the benchmark script: ./bin/benchmark --drivers driver-cc.yaml workload.yaml"
echo ""

